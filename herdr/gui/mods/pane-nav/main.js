// TUI pane keys the app lacks: last (back-jump across tabs and spaces) and cycle (with wrap).
// Lives in an empty strip of the mtfu layout, because <mod>.<command> only reaches shown copies.
import { div } from "gpui-kit";
import { hc, home, openOverlay, agents, focused, panes, spaces, run, notify, nextCommand } from "herdr";

const MAX = 50;

export default class PaneNav {
  init(_p, cx) {
    this.history = [];
    cx.timer.every(150, () => this.record());
    cx.spawn(async () => {
      for (;;) {
        const c = await nextCommand();
        try {
          await this.command(c);
        } catch (e) {
          notify({ title: "pane-nav: " + c, body: String(e), level: "error" });
        }
      }
    });
  }

  record() {
    const f = focused();
    if (!f?.pane || this.history.at(-1)?.pane === f.pane) return;
    this.history = this.history.filter((h) => h.pane !== f.pane);
    this.history.push({ pane: f.pane, tab: f.tab, space: f.space });
    if (this.history.length > MAX) this.history.shift();
  }

  async popup(script) {
    const source = focused()?.space;
    const space = spaces().find((s) => s.id === source);
    if (!space || space.machine) throw new Error("Open a local space first.");
    const args = ["run", "--bg", "--json", "--no-parent", "--rm", "--cwd", home(),
      "--", "pwsh", "-NoProfile", "-File", home() + "/dotfiles/herdr/shared/" + script + ".ps1"];
    if (script === "remove-worktree") args.push("-SourceSpace", source);
    const result = await hc(args);
    if (result.code !== 0) throw new Error(result.stderr || result.stdout);
    const terminal = JSON.parse(result.stdout).address;
    if (!terminal) throw new Error("No terminal returned by hc");
    try {
      openOverlay({ kind: "dialog", modal: true, width: 0.8, height: 0.68,
        layout: { type: "block", content: { terminal } } });
    } catch (e) {
      run("terminal.kill", { terminal });
      throw e;
    }
  }

  async command(c) {
    if (["open-space", "remove-worktree", "prune-worktrees"].includes(c)) return this.popup(c);
    if (c === "last") this.last();
    else if (c === "next") this.cycle(1);
    else if (c === "prev") this.cycle(-1);
    else if (c === "main-tasks") this.main("tasks");
    else if (c === "main-shell") this.main("shell");
    else if (c === "waiting") this.waiting(1);
    else if (c === "waiting-prev") this.waiting(-1);
    else if (c === "urgent") this.waiting(1, true);
  }

  // ctrl-alt-/ and ctrl-alt-\: straight to Main's tab, no terminal opened. Main is made once by hand: a space
  // named Main (moved to the top) with tabs named shell and tasks; spaces survive restarts.
  main(name) {
    const s = spaces().find((x) => x.name === "Main");
    const t = s?.tabs.find((x) => x.name === name);
    if (s && t) {
      if (!s.active) run("space.select", { id: s.id });
      if (!t.active) run("tab.select", { id: t.id });
      return;
    }
    notify({ title: `No "${name}" tab in a space named Main`, body: "Run once: pwsh ~\\dotfiles\\herdr\\gui\\main.ps1", level: "warning" });
  }

  // Keep each status in sidebar order. Cycling reaches every waiting agent,
  // while the urgent shortcut starts at the highest priority on every press.
  waiting(step, urgent = false) {
    const list = agents();
    const order = ["blocked", "done", "idle"];
    const queue = order.flatMap((status) => list.filter((a) => a.status === status));
    const current = queue.findIndex((a) => a.focused);
    if (queue.length > (current < 0 ? 0 : 1)) {
      if (urgent) return run("agent.focus", { terminal: queue.find((a) => !a.focused).address });
      const start = current < 0 && step < 0 ? 0 : current;
      return run("agent.focus", { terminal: queue[(start + step + queue.length) % queue.length].address });
    }
    notify({ title: "No other agent is waiting", level: "info" });
  }

  last() {
    this.record();
    const alive = new Set(panes().map((p) => p.pane));
    this.history = this.history.filter((h) => alive.has(h.pane));
    const target = this.history.at(-2);
    if (target) this.jump(target);
  }

  cycle(step) {
    const tab = focused()?.tab;
    const list = panes().filter((p) => p.tab === tab);
    if (list.length < 2) return;
    const i = list.findIndex((p) => p.focused);
    run("pane.focus", { pane: list[(i + step + list.length) % list.length].pane });
  }

  jump({ pane, tab, space }) {
    const s = spaces().find((x) => x.id === space);
    if (s && !s.active) run("space.select", { id: space });
    if (s && !s.tabs.find((t) => t.id === tab)?.active) run("tab.select", { id: tab });
    run("pane.focus", { pane });
  }

  render() {
    return div();
  }
}
