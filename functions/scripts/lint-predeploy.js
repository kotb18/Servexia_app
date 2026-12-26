"use strict";

// Firebase predeploy lint runner that works with npm.cmd/PowerShell on Windows
// as well as normal Node environments on macOS/Linux.
const path = require("node:path");
const {spawnSync} = require("node:child_process");

const functionsDir = path.resolve(__dirname, "..");
const eslintCli = path.join(
    functionsDir, "node_modules", "eslint", "bin", "eslint.js");
const result = spawnSync(
    process.execPath, [eslintCli, "."], {
      cwd: functionsDir,
      stdio: "inherit",
    });

if (result.error) {
  console.error("Unable to run ESLint:", result.error.message);
  process.exit(1);
}
process.exit(result.status === null ? 1 : result.status);
