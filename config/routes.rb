Infotable::Engine.routes.draw do
  # Main table routes
  get "tables/:table_name", to: "tables#show", as: :table
  get "tables/:table_name/data", to: "tables#data", as: :table_data
  get "tables/:table_name/export", to: "tables#export", as: :table_export
  get "tables/:table_name/ids", to: "tables#ids", as: :table_ids
  get "tables/:table_name/footer", to: "tables#footer", as: :table_footer

  # `handler:` batch actions (JSON body: ids, or all + except, and fields; the table's state in the query string)
  post "tables/:table_name/batch_actions/:batch_action", to: "batch_actions#create", as: :table_batch_action

  # Editing of `editable:` columns (?column=name: one cell inline, without it the modal form)
  get "tables/:table_name/rows/:id/edit", to: "rows#edit", as: :edit_table_row
  patch "tables/:table_name/rows/:id", to: "rows#update", as: :table_row
  # One row as the table renders it, for live updates (a row outside the table's query is a 404)
  get "tables/:table_name/rows/:id", to: "rows#show"
end
