# Live updates

A table with `live_updates` keeps open pages in step with changes your app makes elsewhere: another user's edit, a background job, an import. This guide sets it up end to end and explains what a broadcast can and cannot show. The DSL is in [Live updates](../README.md#live-updates) in the README.

## How it works

1. The page renders the table with `turbo_stream_from`, which subscribes it to a signed Turbo stream of the table (and of what the `live_updates` block returns).
2. After a change, your app calls `Infotable.broadcast_row_update`, `broadcast_row_remove` or `broadcast_refresh`.
3. The broadcast sends each subscribed page a signal that names the row (its dom id and id) and what happened, never the row's data.
4. A page that shows the row reads it again from `GET /infotable/tables/:table_name/rows/:id`, with that user's session, and replaces it. A refresh reloads the rows with the user's search, filters, sort and page.

## Set up Action Cable

Live updates use Action Cable through turbo-rails' `Turbo::StreamsChannel`. A new Rails 8 app has all of it. Check these in an older or trimmed app:

1. Action Cable is loaded: `config/application.rb` requires `rails/all`, or `action_cable/engine`. Rails then serves it at `/cable`.

2. Your JavaScript imports turbo-rails, which defines the `<turbo-cable-stream-source>` element that `turbo_stream_from` renders:

   ```javascript
   // app/javascript/application.js
   import "@hotwired/turbo-rails"
   ```

3. `config/cable.yml` uses an adapter that every process of your app shares:

   ```yaml
   development:
     adapter: async   # only broadcasts made inside the server process arrive

   production:
     adapter: solid_cable   # or redis, or postgresql
   ```

   The `async` adapter delivers a broadcast only to pages connected to the same process. A broadcast from `bin/rails console`, a job in a separate worker (Solid Queue, Sidekiq) or a second server process never reaches them. To try live updates from the console in development, switch development to the adapter you use in production. On PostgreSQL, `adapter: postgresql` needs nothing more than the `pg` gem.

Nothing on the JavaScript side needs registering: the `infotable--table` controller handles the signals.

## Turn it on for a table

```ruby
class OrdersTable < Infotable::Base
  query { |controller| Order.where(account: controller.current_account) }
  live_updates { |controller| controller.current_account }
end
```

The block gets the controller and returns what splits the stream. Here each account has its own stream, so a page of one account never hears about another account's orders. Plain `live_updates` puts every page of the table on one stream.

A page gets no stream when the block returns `nil` or when the table's `authorize` refuses.

## Broadcast after a change

Call the broadcasts after the transaction commits. A broadcast inside the transaction makes pages read the row before the change is visible to them.

```ruby
class Order < ApplicationRecord
  belongs_to :account

  after_update_commit  { Infotable.broadcast_row_update(OrdersTable, self, to: account) }
  after_destroy_commit { Infotable.broadcast_row_remove(OrdersTable, self, to: account) }
  after_create_commit  { Infotable.broadcast_refresh(OrdersTable, to: account) }
end
```

- `to:` must be what the `live_updates` block returns for the pages that should hear it: the same record, or the same Array (`[account, :admins]`). With plain `live_updates`, leave `to:` out.
- The table is its class or its name (`:orders_table`).
- A broadcast for a table without `live_updates` raises `ArgumentError`.
- A new record gets `broadcast_refresh`, not a row update: its place on each page depends on that user's sort, filters and page.
- `update_all`, `delete_all` and `insert_all` run no callbacks. After them, call `Infotable.broadcast_refresh` yourself, for example at the end of a batch action's `handler:`.
- A change to another model that a column shows (an association column's author name, a `value:` that reads `order.customer`) needs a broadcast from that model too:

  ```ruby
  class Customer < ApplicationRecord
    after_update_commit { Infotable.broadcast_refresh(OrdersTable, to: account) }
  end
  ```

Broadcasts are sent synchronously in the calling thread. Each one is a single message to the cable adapter, so a callback costs about as much as one Redis or database write.

## What each page does

The table in [Live updates](../README.md#live-updates) lists what each broadcast makes an open page do. Two consequences matter when you pick a broadcast:

- A row update re-reads the row through the table's `query`, not through the user's search, filters or scope tab. A change that moves a row out of a user's filters leaves it on that page until the next load.
- A row update does not reload footer totals or scope tab counts.

Broadcast a refresh when either matters.

## Security model

The stream says which rows changed. It never carries what is in them.

- **Who can subscribe.** `turbo_stream_from` signs the stream name with your app's `secret_key_base`, and `Turbo::StreamsChannel` refuses a name with a wrong signature. A page can only subscribe to a stream the server rendered for it, and the server renders one only when `authorize` accepts the user and the `live_updates` block returns a value. A user cannot listen to another account's stream by guessing its name.
- **What a subscriber learns.** The dom id and id of a changed row, nothing else.
- **What a subscriber sees.** Each page reads the row from the engine with its own session. The engine runs `authorize` (403), looks the row up in the table's `query` (404, and the page removes the row), and renders it with the user's theme and `authorize_edit`. A broadcast cannot show anyone a row that the table would not show them.

So a stream split by account is not what protects the data. It keeps pages from hearing ids of other accounts, and keeps each broadcast from making pages that cannot show the row send a request.

Rendering the row into the broadcast would skip all of the per-user checks above, and could not know each user's theme or edit rights. The cost of re-reading it is one small request per page that shows the row. `broadcast_refresh` costs a page load for every subscribed page, so prefer row updates.

## Troubleshooting

**Nothing changes on the page.**

1. Check that the page has the stream: the table's wrapper contains a `<turbo-cable-stream-source>` element. Without it, the table has no `live_updates`, `authorize` refused, or the block returned `nil`.
2. Check the WebSocket: the browser's network tab shows a connection to `/cable` with a `confirm_subscription` message for `Turbo::StreamsChannel`. A `reject_subscription` means the signed stream name was refused; reload the page.
3. Check the adapter. With `async`, broadcasts from the console, a job worker or another server process do not arrive (see [Set up Action Cable](#set-up-action-cable)).
4. Check `to:`. A broadcast with `to: account` reaches pages whose block returned that account. `to: account.id` is a different stream.

**The row disappears after an update.** The engine answered 404: the row is no longer in the table's `query` for that user, which is the intended result. Check the query's scoping if that is wrong.

**A broadcast raises `ArgumentError`.** The table has no `live_updates`.

## Try it in the dummy app

The `/rows` page of the dummy app (`test/dummy/app/infotable/detailed_users_table.rb`) has `live_updates`. Its development cable adapter is `async`, so a broadcast from `bin/rails console` does not reach the server. With the dummy app on PostgreSQL (the default), set `adapter: postgresql` under `development:` in `test/dummy/config/cable.yml` and restart the server; the `pg` gem is already in the bundle. Then open `/rows` in two windows, change a user in the console and run:

```ruby
Infotable.broadcast_row_update(DetailedUsersTable, User.first)
```
