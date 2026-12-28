// The Community page's rewrite demo.
(() => {
  const page = document.querySelector(".community-page");
  if (!page) return;

  // The demo's tabs, with arrow-key support.
  function tablist(tabs, show) {
    function select(tab, focus = false) {
      for (const other of tabs) {
        const active = other === tab;
        other.setAttribute("aria-selected", String(active));
        other.tabIndex = active ? 0 : -1;
      }
      if (focus) tab.focus();
      show(tab);
    }
    for (const tab of tabs) {
      tab.addEventListener("click", () => select(tab));
      tab.addEventListener("keydown", (event) => {
        const step = { ArrowRight: 1, ArrowLeft: -1 }[event.key];
        if (step) select(tabs[(tabs.indexOf(tab) + step + tabs.length) % tabs.length], true);
      });
    }
  }

  // Rewrite demo.
  const demoTabs = [...page.querySelectorAll(".demo-tabs [role=tab]")];
  if (demoTabs.length) {
    tablist(demoTabs, (tab) => {
      for (const panel of page.querySelectorAll(".demo-panel")) {
        panel.hidden = panel.id !== tab.getAttribute("aria-controls");
      }
    });
  }

})();
