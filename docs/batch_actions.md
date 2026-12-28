# Batch actions

A batch action runs on the rows a user ticks: archive them, publish them, move them to a category. This guide helps you pick between the two kinds of action, write each one, and check what reaches your code. [Batch actions](../README.md#batch-actions) in the README lists the options.

## Pick `handler:` or `url:`

A `handler:` action is a Proc that the engine runs. A `url:` action sends the ids to an endpoint of your app.

| | `handler:` | `url:` |
|---|---|---|
| Who runs it | The engine, at `POST /infotable/tables/:table_name/batch_actions/:action` | Your controller, at your route |
| Table's `authorize` | Checked by the engine (403) | Not checked: your controller authorizes |
| Which rows | The engine finds the selected rows in the table's `query`, under the user's scope tab, filters and search, and runs `if:` on each | The ids the browser sends. `batch_scope` checks them against the `query` and `if:` |
| "Select all N matching" | No limit: the browser sends the table's state, the engine finds the rows | The browser fetches the ids first, at most `config.max_select_all` (50,000) |
| `fields:` values | The handler's second argument | `params[:fields]` |
| Answer | A message above the table, and the table reloads | Your redirect or Turbo Stream |
| `method:` | Always POST (`method:` raises `ArgumentError`) | `:get`, `:post`, `:put`, `:patch` or `:delete` |
| `batch.infotable` event | Yes | No |

Use `handler:` unless the action needs your own response: a redirect to another page, a file download, or a flow that already has its controller.

## Write a handler

```ruby
class PostsTable < Infotable::Base
  query { |controller| controller.current_user.posts }

  batch_actions do
    action :archive, color: :warning, confirm: "Archive %{count} posts?",
                     handler: ->(posts) { posts.update_all(archived_at: Time.current) }

    action :publish, if: ->(post) { post.draft? },
                     handler: ->(posts, _fields, controller) {
                       posts.find_each { |post| post.publish!(by: controller.current_user) }
                       "Published #{posts.size} posts"
                     }
  end
end
```

The handler gets up to three arguments; take only the ones you need:

1. `records`: the rows, as a relation of the model by primary key. It holds only rows that the user can see in the table and that the action's `if:` accepts.
2. `fields`: the values of the action's `fields:`, as strings.
3. `controller`: the engine's controller. It inherits from `config.parent_controller`, so `current_user` and your other helpers are there.

The return value decides the message above the table:

- A String is shown as a notice.
- `{ alert: "..." }` is shown as an alert, `{ notice: "..." }` as a notice.
- Anything else shows "Archive: 12 rows".

When the action's `if:` skipped selected rows, the message says how many. An exception in the handler is a 500, and the user sees "The action could not be run". Nothing is rolled back for you: wrap the handler's work in a transaction when it must be all or nothing.

### Large selections

"Select all N matching" can select every row of a large table. The engine collects the primary keys of the rows before it calls the handler, so `records` is cheap to pass on, but work done row by row inside the request can time out. Enqueue a job instead:

```ruby
action :reindex, handler: ->(posts, _fields, controller) {
  ReindexPostsJob.perform_later(posts.ids, requested_by: controller.current_user)
  "Reindexing #{posts.size} posts in the background"
}
```

`update_all` and `delete_all` run no model callbacks. A table with `live_updates` needs an `Infotable.broadcast_refresh` after them, or other users' pages keep the old rows (see [Live updates](live_updates.md)).

## Write an endpoint for a `url:` action

The browser sends the ids in a JSON body through a Turbo form submission. Your endpoint reads them as a normal Rails param.

1. Add the action to the table:

   ```ruby
   batch_actions do
     action :publish, url: "/posts/publish", method: :patch, if: ->(post) { post.draft? },
                      fields: { note: :textarea }
   end
   ```

2. Add the route:

   ```ruby
   # config/routes.rb
   resources :posts do
     patch :publish, on: :collection
   end
   ```

3. Write the controller action:

   ```ruby
   class PostsController < ApplicationController
     def publish
       posts = PostsTable.batch_scope(:publish, params[:ids], self)
       posts.find_each { |post| post.publish!(note: params.dig(:fields, :note)) }
       redirect_to posts_path, notice: "Published #{posts.size} posts", status: :see_other
     end
   end
   ```

What the endpoint receives:

- `params[:ids]`: an Array of strings, the checkbox values of the selected rows (the primary key, or the `id_method:` of `checkbox_column`). A `url:` action with `if:` gets only the ids its `if:` accepted in the browser.
- `params[:fields]`: the dialog's values, when the action has `fields:`.
- The verb of `method:`. `put`, `patch` and `delete` arrive as a POST with an `X-HTTP-Method-Override` header, which Rails' `Rack::MethodOverride` middleware turns into that verb. A `get` action is a visit with `ids[]` in the URL, so use another verb for large selections.
- Rails' CSRF token: Turbo sends it as the `X-CSRF-Token` header, from the `csrf_meta_tags` in your layout.

Answer with a redirect (`status: :see_other`, so Turbo follows it with a GET) or a Turbo Stream.

`batch_scope(name, ids, controller)` returns the rows of the table's `query` (run with `controller`) whose ids are in `ids` and that the action's `if:` accepts, as a relation. It does not run the table's `authorize`, and it does not apply the user's scope tab, filters or search: the ids already name the rows.

## Check what reaches your code

The browser decides nothing on its own. A user can send any ids, any field values and any action name.

For a `handler:` action, the engine checks in this order:

1. The table's `authorize` (403).
2. The action exists and is a `handler:` action (404).
3. The `fields:` values: a missing required value, or a choice that the select does not offer, is a 422 with the error in the dialog.
4. The rows: only rows of the table's `query`, under the scope tab, filters and search of the request, and only those whose `if:` accepts them. A row the user cannot see in the table is never passed to the handler.

For a `url:` action, your endpoint is an ordinary Rails action:

- Authenticate and authorize it as you would any other action. `batch_scope` does not run `authorize`.
- Pass `params[:ids]` through `batch_scope`, or through your own scoping, before you touch the rows. The browser's `if:` check is a hint for the user.
- Check `params[:fields]` yourself. The engine does not see them.
- Keep Rails' forgery protection on. The request carries the CSRF token.

## Read the selection in JavaScript

`checkbox_column` adds the checkboxes without an action bar, for your own JavaScript. The table fires `infotable:selection-changed` on its wrapper element on every change. The event bubbles.

```javascript
document.addEventListener("infotable:selection-changed", (event) => {
  const { table, ids, all, count } = event.detail
  if (all) console.log(`${table}: all ${count} matching rows`)   // ids is empty
  else console.log(`${table}: ${ids.join(", ")}`)
})
```

With every matching row selected, `all` is `true` and `ids` is empty: the browser does not have the ids. `GET /infotable/tables/:table_name/ids` with the table's params returns them as `{ "ids": [...], "truncated": false }`, at most `config.max_select_all`.

## Try it in the dummy app

- `/moderation` (`test/dummy/app/infotable/moderation_posts_table.rb`): `handler:` actions, one with `if:` and one with a dialog, next to a `url:` action.
- The `url:` action posts to `PostsController#batch` (`test/dummy/app/controllers/posts_controller.rb`), which shows what it received.
- `/rows` (`test/dummy/app/infotable/detailed_users_table.rb`): a `handler:` action with `if:`.
