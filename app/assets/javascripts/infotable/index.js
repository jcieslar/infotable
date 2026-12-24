// InfoTable JavaScript entry point
// This works with any bundler: importmap, esbuild, webpack, vite, etc.

import TableController from "./controllers/table_controller";
import DrawerController from "./controllers/drawer_controller";
import EditorController from "./controllers/editor_controller";
import KeyboardController from "./controllers/keyboard_controller";

// Export controllers for manual registration
export { TableController, DrawerController, EditorController, KeyboardController };

// Auto-register function for convenience
export function registerInfotableControllers(application) {
  application.register("infotable--table", TableController);
  application.register("infotable--drawer", DrawerController);
  application.register("infotable--editor", EditorController);
  application.register("infotable--keyboard", KeyboardController);
}
