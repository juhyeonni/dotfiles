// A footer laid out like the Claude Code statusline (ccstatusline): model | context | branch | changes
// on the left, session cost on the right where ccstatusline puts the account. The 256-color indexes
// are the ones ccstatusline 2.2 emits for its cyan / brightBlack / magenta / yellow / blue. Extension
// statuses, shown by the built-in footer, go on a second line.

import { execFile } from "node:child_process";
import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";
import { truncateToWidth, visibleWidth } from "@earendil-works/pi-tui";

const color = (index: number) => (s: string) => `\x1b[38;5;${index}m${s}\x1b[39m`;
const cyan = color(30);
const gray = color(59);
const magenta = color(96);
const yellow = color(178);
const blue = color(26);
const SEP = gray(" | ");
const GIT_TTL_MS = 5000;

const tokens = (n: number) => (n < 1000 ? `${n}` : n < 1e6 ? `${(n / 1000).toFixed(1)}k` : `${(n / 1e6).toFixed(1)}M`);

function sessionCost(ctx: ExtensionContext): number {
  let cost = 0;
  for (const e of ctx.sessionManager.getEntries() as any[]) {
    const usage =
      e.type === "message" && (e.message.role === "assistant" || e.message.role === "toolResult")
        ? e.message.usage
        : e.usage;
    cost += usage?.cost?.total ?? 0;
  }
  return cost;
}

export default function (pi: ExtensionAPI) {
  let changes = "";
  let checkedAt = 0;
  let rerender = () => {};

  function refreshGit(cwd: string) {
    if (Date.now() - checkedAt < GIT_TTL_MS) return;
    checkedAt = Date.now();
    execFile("git", ["diff", "--shortstat", "HEAD"], { cwd, timeout: 2000 }, (err, out) => {
      const add = /(\d+) insertion/.exec(out)?.[1] ?? "0";
      const del = /(\d+) deletion/.exec(out)?.[1] ?? "0";
      const next = err ? "(no git)" : `(+${add},-${del})`;
      if (next !== changes) {
        changes = next;
        rerender();
      }
    });
  }

  pi.on("session_start", async (_event, ctx) => {
    if (!ctx.hasUI) return;
    ctx.ui.setFooter((tui, _theme, footerData) => {
      rerender = () => tui.requestRender();
      const unsub = footerData.onBranchChange(() => {
        checkedAt = 0;
        refreshGit(ctx.cwd);
        tui.requestRender();
      });
      return {
        dispose: unsub,
        invalidate() {},
        render(width: number): string[] {
          refreshGit(ctx.cwd);
          const usage = ctx.getContextUsage();
          const left = [
            cyan((ctx.model?.name ?? ctx.model?.id ?? "no model").replace(/^Claude /, "")),
            gray(tokens(usage?.tokens ?? 0)),
            magenta(`⎇ ${footerData.getGitBranch() ?? "no git"}`),
            changes && yellow(changes),
          ].filter(Boolean).join(SEP);
          const right = blue(`$${sessionCost(ctx).toFixed(3)}`);
          const pad = " ".repeat(Math.max(1, width - visibleWidth(left) - visibleWidth(right)));
          const lines = [truncateToWidth(left + pad + right, width)];

          const statuses = [...footerData.getExtensionStatuses().values()].join(gray(" · "));
          if (statuses) lines.push(truncateToWidth(statuses, width));
          return lines;
        },
      };
    });
  });
}
