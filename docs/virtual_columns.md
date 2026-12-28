# Virtual and computed columns

A column does not have to be an attribute of the model. Its value can come from your query's `SELECT`: a count over a join, a subquery or a calculation. InfoTable then needs the SQL expression behind the value, because filters and sorting cannot use a `SELECT` alias. Which option holds that expression depends on whether the value is an aggregate.

| The value is | Example | Column options | Filters go in | Sorting uses |
|--------------|---------|----------------|---------------|--------------|
| An aggregate of a grouped query | `COUNT(products.id)` with `GROUP BY shops.id` | `virtual: true, virtual_sql: "COUNT(products.id)"` | `HAVING` | `virtual_sql` |
| One value per row | `(SELECT COUNT(*) FROM orders WHERE orders.user_id = users.id)`, `posts.views_count * posts.likes_count`, `authors.name` of a join | `sql: "..."` | `WHERE` | `sql` |

A row-level expression with `virtual: true` and `virtual_sql:` fails as soon as a user filters by it. The filter goes in `HAVING`, and the query has no `GROUP BY`: PostgreSQL answers `GroupingError`, SQLite "HAVING clause on a non-aggregate query".

## Aggregate columns

```ruby
class ShopsTable < Infotable::Base
  query do
    Shop.select("shops.*", "COUNT(products.id) AS products_count", "SUM(products.price) AS products_value")
      .left_joins(:products)
      .group("shops.id")
  end

  column :name, sortable: true, filterable: true

  column :products_count,
    label: "Products",
    type: :integer,
    sortable: true,
    filterable: true,
    filter_type: :number,
    virtual: true,
    virtual_sql: "COUNT(products.id)"

  column :products_value,
    label: "Value",
    type: :decimal,
    sortable: true,
    filterable: true,
    filter_type: :number,
    virtual: true,
    virtual_sql: "SUM(products.price)",
    formatter: :currency
end
```

- The column's name is the `SELECT` alias (`AS products_count`). The cell reads the value from it.
- `virtual_sql` is the expression without the alias. Filters use it in `HAVING` (`HAVING COUNT(products.id) >= 10`), sorting in `ORDER BY`. Without it, sorting by the column fails: InfoTable sorts by `shops.products_count`, which is not a column of `shops`.
- Filters on the other columns of the table still go in `WHERE`, so a user can combine both kinds.
- Search skips a `virtual:` column without `sql:`. A search condition goes in `WHERE`, where an aggregate cannot.
- [Footer totals](../README.md#footer-totals) on an aggregate column add up the groups: `aggregate: :sum` on `products_count` is the number of products over every matching shop.

Other aggregate functions work the same way:

```ruby
query do
  Product.select("products.*", "AVG(reviews.rating) AS avg_rating", "MAX(order_items.created_at) AS last_sold_at")
    .left_joins(:reviews, :order_items)
    .group("products.id")
end

column :avg_rating,
  type: :decimal,
  sortable: true,
  filterable: true,
  filter_type: :number,
  virtual: true,
  virtual_sql: "AVG(reviews.rating)",
  formatter: ->(value, record) { value ? "#{number_with_precision(value, precision: 1)} / 5" : "-" }

column :last_sold_at,
  type: :datetime,
  sortable: true,
  filterable: true,
  filter_type: :date,
  virtual: true,
  virtual_sql: "MAX(order_items.created_at)"
```

## Row-level computed columns

A subquery, a calculation or a joined table's column has one value per row. Give it `sql:`:

```ruby
class UsersTable < Infotable::Base
  query do
    User.select("users.*", "(SELECT COUNT(*) FROM orders WHERE orders.user_id = users.id) AS orders_count")
  end

  column :name, sortable: true, searchable: true

  column :orders_count,
    type: :integer,
    sortable: true,
    filterable: true,
    filter_type: :number,
    sql: "(SELECT COUNT(*) FROM orders WHERE orders.user_id = users.id)"
end
```

```ruby
class PostsTable < Infotable::Base
  query { Post.select("posts.*", "(posts.views_count * posts.likes_count) AS engagement") }

  column :engagement,
    type: :integer,
    sortable: true,
    filterable: true,
    filter_type: :number,
    sql: "(posts.views_count * posts.likes_count)"
end
```

- Name the table of every column in the expression (`posts.views_count`, not `views_count`). A join in the query, or one added later, can make a bare name ambiguous.
- A `sql:` column can also be searched (`searchable: true`).
- `sort_sql:` sorts by another expression than the one filters use, for example filter by an id and sort by a name.
- A column that shows a joined table's value needs no alias: in a query that joins `authors`, `column :author_name, sql: "authors.name", value: ->(post) { post.author.name }` filters, sorts and searches by `authors.name`. For a `belongs_to`, an [association column](../README.md#association-columns) needs neither the join nor `sql:`.

## Try it in the dummy app

`test/dummy/app/infotable/comments_table.rb` (the `/comments` page) has a subquery column, `author_total_comments`, with `sql:`.
