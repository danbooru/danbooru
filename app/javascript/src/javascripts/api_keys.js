import Alpine from "@alpinejs/csp";

// The permissions table in the API key form. Each endpoint has a checkbox for each of its actions, marked with
// `data-access="read"` or `data-access="write"`, and Read and Write checkboxes that tick all of its read or write
// actions. The Read and Write checkboxes show as partially checked when only some of those actions are ticked.
Alpine.data("apiKeyPermissions", () => ({
  init() {
    this.sync();
  },

  update(event) {
    let access = event.target.dataset.toggleAccess;

    if (access) {
      event.target.closest("tr").querySelectorAll(`input[data-access=${access}]`).forEach((checkbox) => {
        checkbox.checked = event.target.checked;
      });
    }

    this.sync();
  },

  // Select only the actions listed in the button's `data-permissions` attribute.
  selectPermissions(event) {
    let permissions = event.currentTarget.dataset.permissions.split(" ");

    this.$root.querySelectorAll("input[data-access]").forEach((checkbox) => {
      checkbox.checked = permissions.includes(checkbox.value);
    });

    this.sync();
  },

  clear() {
    this.$root.querySelectorAll("input[data-access]").forEach((checkbox) => {
      checkbox.checked = false;
    });

    this.sync();
  },

  sync() {
    this.$root.querySelectorAll("input[data-toggle-access]").forEach((toggle) => {
      let checkboxes = [...toggle.closest("tr").querySelectorAll(`input[data-access=${toggle.dataset.toggleAccess}]`)];
      let checked = checkboxes.filter((checkbox) => checkbox.checked).length;

      toggle.checked = checked === checkboxes.length;
      toggle.indeterminate = checked > 0 && checked < checkboxes.length;
    });
  },
}));
