export const THEME_KEY = "steering-llms-theme";

export function resolveTheme(stored, systemDark = false) {
  return stored === "light" || stored === "dark"
    ? stored
    : systemDark
      ? "dark"
      : "light";
}

export function nextTheme(current) {
  return current === "dark" ? "light" : "dark";
}

function initialiseTheme() {
  const root = document.documentElement;
  const toggle = document.getElementById("theme-toggle");
  if (!toggle) return;
  const media = window.matchMedia("(prefers-color-scheme: dark)");

  const savedTheme = () => {
    try {
      return localStorage.getItem(THEME_KEY);
    } catch {
      return null;
    }
  };

  const apply = (theme, persist = false) => {
    root.dataset.theme = theme;
    root.style.colorScheme = theme;
    toggle.setAttribute("aria-pressed", String(theme === "dark"));
    toggle.setAttribute(
      "aria-label",
      `Switch to ${theme === "dark" ? "light" : "dark"} theme`,
    );
    if (persist) {
      try {
        localStorage.setItem(THEME_KEY, theme);
      } catch {
        // The visual preference still applies when storage is unavailable.
      }
    }
  };

  apply(resolveTheme(savedTheme(), media.matches));
  toggle.addEventListener("click", () => apply(nextTheme(root.dataset.theme), true));
  media.addEventListener("change", ({ matches }) => {
    if (!savedTheme()) apply(resolveTheme(null, matches));
  });
}

if (typeof document !== "undefined") initialiseTheme();
