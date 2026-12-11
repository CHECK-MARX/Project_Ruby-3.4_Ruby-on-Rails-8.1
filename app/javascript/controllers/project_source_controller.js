import { Controller } from "@hotwired/stimulus";

export default class extends Controller {
  static targets = ["kind", "pane", "folder", "name"];

  connect() {
    this.changeKind();
    const selected = this.folderTarget.selectedOptions[0];
    if (selected?.value && selected.text === this.nameTarget.value) this.suggestedName = selected.text;
  }

  changeKind() {
    for (const pane of this.paneTargets) {
      const active = pane.dataset.sourceKind === this.kindTarget.value;
      pane.hidden = !active;
      for (const control of pane.querySelectorAll("input, select")) control.disabled = !active;
    }
  }

  changeFolder() {
    const selected = this.folderTarget.selectedOptions[0];
    if (selected?.value && (!this.nameTarget.value.trim() || this.nameTarget.value === this.suggestedName)) {
      this.suggestedName = selected.text;
      this.nameTarget.value = this.suggestedName;
    }
  }

}
