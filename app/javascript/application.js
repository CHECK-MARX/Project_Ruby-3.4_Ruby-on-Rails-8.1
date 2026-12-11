import "@hotwired/turbo";
import { Application } from "@hotwired/stimulus";
import UniverseController from "./controllers/universe_controller";
import SnapshotStatusController from "./controllers/snapshot_status_controller";
import DirectoryPickerController from "./controllers/directory_picker_controller";
import ProjectSourceController from "./controllers/project_source_controller";

const stimulus = Application.start();
stimulus.register("universe", UniverseController);
stimulus.register("snapshot-status", SnapshotStatusController);
stimulus.register("directory-picker", DirectoryPickerController);
stimulus.register("project-source", ProjectSourceController);
