# The /themes page, last table: the user picks compact, default or comfortable in the drawer's
# Columns tab, and the browser remembers it. The page starts it compact (`infotable ..., theme: :compact`).
class SwitchableUsersTable < ThemedUsersTable
  theme_switcher
end
