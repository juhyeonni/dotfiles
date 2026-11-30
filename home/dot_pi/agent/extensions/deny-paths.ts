// Mirrors permissions.deny / ask in ~/.claude/settings.json, which pi has no equivalent for.
// A guard against accidents, not a sandbox: bash is matched on the command text, so a command that
// builds the path at runtime gets through.

import { realpathSync } from "node:fs";
import { homedir } from "node:os";
import { basename, isAbsolute, resolve } from "node:path";
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

const HOME = homedir();
const DENY = [".ssh/", ".config/gh/", ".kube/", ".docker/config.json", ".npmrc"];
const PATH_TOOLS = new Set(["read", "write", "edit", "grep", "find", "ls"]);
const ENV_FILE = /^\.env/;
const ENV_IN_COMMAND = /(^|[\s'"=/<>:])\.env[\w.-]*/;
const HOME_PREFIX = String.raw`(?:~|\$HOME|\$\{HOME\}|${HOME.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")})/`;

function absolute(path: string, cwd: string): string {
  const expanded = path === "~" ? HOME : path.startsWith("~/") ? HOME + path.slice(1) : path;
  const abs = isAbsolute(expanded) ? expanded : resolve(cwd, expanded);
  try {
    return realpathSync(abs);
  } catch {
    return abs;
  }
}

function deniedPath(abs: string): string | undefined {
  return DENY.find((rel) => {
    const target = `${HOME}/${rel}`;
    return rel.endsWith("/") ? abs === target.slice(0, -1) || abs.startsWith(target) : abs === target;
  });
}

function deniedInCommand(command: string, cwd: string): string | undefined {
  return DENY.find((rel) => {
    const name = rel.replace(/\/$/, "").replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
    if (new RegExp(HOME_PREFIX + name).test(command)) return true;
    return cwd === HOME && new RegExp(String.raw`(^|[\s'"=<>])(\./)?${name}`).test(command);
  });
}

export default function (pi: ExtensionAPI) {
  pi.on("tool_call", async (event, ctx) => {
    let denied: string | undefined;
    let envTarget: string | undefined;

    if (PATH_TOOLS.has(event.toolName)) {
      const path = (event.input as { path?: string }).path;
      if (!path) return undefined;
      const abs = absolute(path, ctx.cwd);
      denied = deniedPath(abs);
      if (!denied && ENV_FILE.test(basename(abs))) envTarget = path;
    } else if (event.toolName === "bash") {
      const command = (event.input as { command: string }).command;
      denied = deniedInCommand(command, ctx.cwd);
      if (!denied && ENV_IN_COMMAND.test(command)) envTarget = command;
    } else {
      return undefined;
    }

    if (denied) return { block: true, reason: `~/${denied} is denied by deny-paths` };
    if (!envTarget) return undefined;
    if (!ctx.hasUI) return { block: true, reason: ".env access needs confirmation, and there is no UI" };
    const choice = await ctx.ui.select(`.env access (${event.toolName}):\n\n  ${envTarget}\n\nAllow?`, ["Yes", "No"]);
    return choice === "Yes" ? undefined : { block: true, reason: "Blocked by user" };
  });
}
