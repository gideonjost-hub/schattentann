// Tastatur & Maus
export const Input = {
  keys: new Set(),
  pressed: new Set(),
  mouse: new Set(),
  clicked: new Set(),
  mdx: 0,
  mdy: 0,
  wheel: 0,
  locked: false,
  onLockChange: null,

  init(canvas) {
    const block = new Set(["Tab", "Space", "ArrowUp", "ArrowDown"]);
    addEventListener("keydown", (e) => {
      if (block.has(e.code)) e.preventDefault();
      if (!this.keys.has(e.code)) this.pressed.add(e.code);
      this.keys.add(e.code);
    });
    addEventListener("keyup", (e) => this.keys.delete(e.code));
    addEventListener("blur", () => { this.keys.clear(); this.mouse.clear(); });
    addEventListener("mousemove", (e) => {
      if (!this.locked) return;
      this.mdx += e.movementX;
      this.mdy += e.movementY;
    });
    addEventListener("mousedown", (e) => {
      if (!this.locked) return;
      this.mouse.add(e.button);
      this.clicked.add(e.button);
    });
    addEventListener("mouseup", (e) => this.mouse.delete(e.button));
    addEventListener("contextmenu", (e) => e.preventDefault());
    addEventListener("wheel", (e) => { if (this.locked) this.wheel += Math.sign(e.deltaY); }, { passive: true });
    document.addEventListener("pointerlockchange", () => {
      this.locked = document.pointerLockElement === canvas;
      if (!this.locked) this.mouse.clear();
      this.onLockChange?.(this.locked);
    });
    this.canvas = canvas;
  },

  lock() {
    try {
      const p = this.canvas.requestPointerLock();
      if (p && p.catch) p.catch(() => {});
    } catch {}
  },

  down(code) { return this.keys.has(code); },
  hit(code) { return this.pressed.has(code); },

  endFrame() {
    this.pressed.clear();
    this.clicked.clear();
    this.mdx = this.mdy = 0;
    this.wheel = 0;
  },
};
