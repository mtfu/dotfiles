// TUI pane keys the app lacks: last (back-jump across tabs and spaces) and cycle (with wrap).
// Lives in an empty strip of the mtfu layout, because <mod>.<command> only reaches shown copies.
import { div } from "gpui-kit";
import { focused, panes, spaces, run, nextCommand } from "herdr";

const MAX = 50;

export default class PaneNav {
  init(_p, cx) {
    this.history = [];
    cx.timer.every(150, () => this.record());
    cx.spawn(async () => {
      for (;;) {
        const c = await nextCommand();
        try {
          this.command(c);
        } catch (e) {
          console.log(`pane-nav: ${c} failed: ${e}`);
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

  command(c) {
    if (c === "last") this.last();
    else if (c === "next") this.cycle(1);
    else if (c === "prev") this.cycle(-1);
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
