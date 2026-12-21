// https://prettier.io/docs/en/configuration.html

// @ts-check

/** @type {import("prettier").Config} */
const config = {
  plugins: [
    "prettier-plugin-packagejson", // Prettier does not format "package.json" by default.
    "prettier-plugin-sh", // Prettier does not format Bash files by default.
  ],

  overrides: [
    // Allow proper formatting of JSONC files that have JSON file extensions.
    {
      files: ["**/.vscode/*.json", "**/app-settings/**/*.json"],
      options: {
        parser: "jsonc",
      },
    },
  ],

  experimentalOperatorPosition: "start",
};

export default config;
