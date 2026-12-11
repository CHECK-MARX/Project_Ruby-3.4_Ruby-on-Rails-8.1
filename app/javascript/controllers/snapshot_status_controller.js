import { Controller } from "@hotwired/stimulus";
import { visit } from "@hotwired/turbo";

export default class extends Controller {
  static values = { url: String };
  static targets = ["progress", "percent", "description"];

  connect() {
    this.active = true;
    this.timer = setTimeout(() => this.poll(), 800);
  }

  disconnect() {
    this.active = false;
    clearTimeout(this.timer);
    this.request?.abort();
  }

  async poll() {
    this.request = new AbortController();
    try {
      const response = await fetch(this.urlValue, {
        headers: { Accept: "application/json" },
        signal: this.request.signal,
      });
      if (!response.ok) throw new Error("Status API unavailable");
      const { data } = await response.json();
      if (["completed", "partial", "failed"].includes(data.status)) {
        this.active = false;
        visit(window.location.href, { action: "replace" });
        return;
      }
      this.progressTarget.value = data.progress;
      this.percentTarget.textContent = `${data.progress}%`;
      const count = data.files_total ? `${data.files_scanned} / ${data.files_total} ファイル` : "";
      this.descriptionTarget.textContent = [count, data.current_file].filter(Boolean).join(" · ");
    } catch (error) {
      if (error.name !== "AbortError") this.descriptionTarget.textContent = "進捗を再取得しています…";
    }
    if (this.active) this.timer = setTimeout(() => this.poll(), 1700);
  }
}
