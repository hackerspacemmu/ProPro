import { Controller } from "@hotwired/stimulus";

// Expand/collapse for the Overview tab's sections (Project Details, Supervised
// Projects, Pending Proposals, Reviewed Proposals, Pending Topics, Reviewed
// Topics) plus the Collapse all / Expand all header toggle.
//
// Each section pairs a header ([data-collapsible-sections-target="toggle"])
// with its row-list body ([data-collapsible-sections-target="body"]) by a
// shared data-collapsible-sections-section value — the same pairing mental
// model as expandable-rows, but block-shaped and independent of the Groups
// table (which htmx-swaps its tbody).
//
// When a storage-key value is provided, collapsed/expanded state is persisted
// per section in localStorage. Without a saved entry for a section, the
// initial DOM state (whether the body has the "hidden" class) is preserved.
export default class extends Controller {
  static targets = ["toggle", "body", "toggleAllIcon", "toggleAllLabel"];
  static values = { storageKey: String };

  connect() {
    const savedState = this.loadState();

    this.bodyTargets.forEach((body) => {
      const section = body.dataset.collapsibleSectionsSection;
      const collapsed = Object.prototype.hasOwnProperty.call(
        savedState,
        section,
      )
        ? Boolean(savedState[section])
        : body.classList.contains("hidden");

      body.classList.toggle("hidden", collapsed);
      const header = this.findToggle(section);
      if (header) this.setChevron(header, collapsed);
    });

    this.syncToggleAll();
  }

  toggle(event) {
    const header = event.currentTarget;
    const section = header.dataset.collapsibleSectionsSection;
    const body = this.findBody(section);
    if (!body) return;

    const collapsed = body.classList.toggle("hidden");
    this.setChevron(header, collapsed);
    this.saveSectionState(section, collapsed);
    this.syncToggleAll();
  }

  onKeydown(event) {
    if (event.key !== "Enter" && event.key !== " ") return;
    event.preventDefault();
    this.toggle(event);
  }

  toggleAll() {
    const allCollapsed = this.bodyTargets.every((body) =>
      body.classList.contains("hidden"),
    );
    const expand = allCollapsed;

    this.bodyTargets.forEach((body) => {
      const collapsed = !expand;
      body.classList.toggle("hidden", collapsed);
      const header = this.findToggle(body.dataset.collapsibleSectionsSection);
      if (header) this.setChevron(header, collapsed);
    });

    this.saveState();
    this.syncToggleAll();
  }

  syncToggleAll() {
    if (!this.hasToggleAllIconTarget || !this.hasToggleAllLabelTarget) return;

    const allCollapsed = this.bodyTargets.every((body) =>
      body.classList.contains("hidden"),
    );
    this.toggleAllIconTarget.textContent = allCollapsed
      ? "unfold_more"
      : "unfold_less";
    this.toggleAllLabelTarget.textContent = allCollapsed
      ? "Expand all"
      : "Collapse all";
  }

  findBody(section) {
    return this.bodyTargets.find(
      (body) => body.dataset.collapsibleSectionsSection === section,
    );
  }

  findToggle(section) {
    return this.toggleTargets.find(
      (toggle) => toggle.dataset.collapsibleSectionsSection === section,
    );
  }

  setChevron(header, collapsed) {
    const chevron = header.querySelector("[data-collapsible-sections-chevron]");
    chevron?.classList.toggle("rotate-180", collapsed);
    header.setAttribute("aria-expanded", String(!collapsed));
  }

  loadState() {
    if (!this.hasStorageKeyValue || !this.storageKeyValue) return {};

    try {
      const raw = window.localStorage.getItem(this.storageKeyValue);
      const parsed = raw ? JSON.parse(raw) : {};
      return parsed && typeof parsed === "object" && !Array.isArray(parsed)
        ? parsed
        : {};
    } catch {
      return {};
    }
  }

  saveSectionState(section, collapsed) {
    if (!this.hasStorageKeyValue || !this.storageKeyValue) return;

    const state = this.loadState();
    state[section] = collapsed;
    this.writeState(state);
  }

  saveState() {
    if (!this.hasStorageKeyValue || !this.storageKeyValue) return;

    const state = this.loadState();
    this.bodyTargets.forEach((body) => {
      state[body.dataset.collapsibleSectionsSection] =
        body.classList.contains("hidden");
    });

    this.writeState(state);
  }

  writeState(state) {
    try {
      window.localStorage.setItem(this.storageKeyValue, JSON.stringify(state));
    } catch {
      // Ignore storage quota or privacy-mode errors.
    }
  }
}
