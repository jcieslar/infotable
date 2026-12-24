// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import "@hotwired/turbo-rails"
import { Application } from "@hotwired/stimulus"
import { eagerLoadControllersFrom } from "@hotwired/stimulus-loading"

// Start Stimulus application
const application = Application.start()

// Configure Stimulus development experience
application.debug = true
window.Stimulus = application

// Load all controllers from infotable engine
import TableController from "controllers/infotable/table_controller"
import DrawerController from "controllers/infotable/drawer_controller"
import EditorController from "controllers/infotable/editor_controller"
import ThemeSwitcherController from "controllers/infotable/theme_switcher_controller"
import KeyboardController from "controllers/infotable/keyboard_controller"

application.register("infotable--table", TableController)
application.register("infotable--drawer", DrawerController)
application.register("infotable--editor", EditorController)
application.register("infotable--theme-switcher", ThemeSwitcherController)
application.register("infotable--keyboard", KeyboardController)

console.log("InfoTable Dummy App loaded!")
console.log("Stimulus controllers registered:", Array.from(application.router.modulesByIdentifier.keys()))
