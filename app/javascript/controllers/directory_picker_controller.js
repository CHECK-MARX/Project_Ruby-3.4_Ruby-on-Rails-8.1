import { Controller } from "@hotwired/stimulus";

export default class extends Controller {
  static targets = ["path", "browser"];

  choose(event) {
    this.pathTarget.value = event.currentTarget.dataset.directoryPath;
    this.browserTarget.open = false;
    this.pathTarget.focus();
  }
}
