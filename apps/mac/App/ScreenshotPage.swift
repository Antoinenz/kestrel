import WebKit

/// What a screenshot asks of the page. It runs apart from the page's own scripts, which can only notice that the page scrolls.
enum ScreenshotPage {
    static let world = WKContentWorld.world(name: "screenshot")

    /// Everything is in CSS pixels. `start` finds out what scrolls and how large it is, `go` brings one part of it into view, and
    /// `end` leaves the page as it was.
    static let script = """
    if (globalThis.shot) return true;
    const sleep = ms => new Promise(done => setTimeout(done, ms));
    // A page that nobody can see paints no frames.
    const frames = () => Promise.race([sleep(200), new Promise(done => requestAnimationFrame(() => requestAnimationFrame(done)))]);
    const all = function* (root) { for (const e of root.querySelectorAll('*')) { yield e; if (e.shadowRoot) yield* all(e.shadowRoot); } };
    const up = e => e.parentElement ?? e.getRootNode()?.host ?? null;
    const holds = (a, b) => { for (let e = b; e; e = up(e)) if (e === a) return true; return false; };
    const root = () => document.scrollingElement ?? document.documentElement;
    const scrolls = e => e.scrollHeight > e.clientHeight + 1 && /auto|scroll|overlay/.test(getComputedStyle(e).overflowY)
                      || e.scrollWidth > e.clientWidth + 1 && /auto|scroll|overlay/.test(getComputedStyle(e).overflowX);
    const round = r => [r.left, r.top, r.width, r.height];
    const S = globalThis.shot = {
        leaf: null, el: null, undo: new Map(), places: [], fixed: new Map(),

        // Pointing
        at(x, y) {
            this.stay();
            const v = visualViewport, p = [x / v.scale + v.offsetLeft, y / v.scale + v.offsetTop];
            let e = document.elementFromPoint(...p);
            for (let inner; e?.shadowRoot && (inner = e.shadowRoot.elementFromPoint(...p)) && inner !== e;) e = inner;
            if (e !== this.leaf) this.leaf = this.el = e;
            return this.box();
        },
        // The arrow keys: what is around it, and back.
        wider() { const e = this.el && up(this.el); if (e) this.el = e; return this.box(); },
        narrower() { let e = this.leaf; while (e && e !== this.el && up(e) !== this.el) e = up(e); if (e) this.el = e; return this.box(); },
        box() {
            if (!this.el?.isConnected) return null;
            const r = this.el.getBoundingClientRect(), v = visualViewport;
            return [(r.left - v.offsetLeft) * v.scale, (r.top - v.offsetTop) * v.scale, r.width * v.scale, r.height * v.scale];
        },
        // Without the scrollbars, which are never in the picture.
        view() { const e = document.documentElement, b = root(); return [Math.min(innerWidth, b.clientWidth || e.clientWidth), Math.min(innerHeight, b.clientHeight || e.clientHeight)]; },

        // Taking
        set(e, name, value) {
            if (!this.undo.has(e)) this.undo.set(e, { had: e.hasAttribute('style'), old: {} });
            const old = this.undo.get(e).old;
            old[name] ??= [e.style.getPropertyValue(name), e.style.getPropertyPriority(name)];
            e.style.setProperty(name, value, 'important');
        },
        keep(e) { if (this.places.some(p => p[0] === e)) this.stay(); else this.places.push([e, e.scrollLeft, e.scrollTop]); },
        // Where the user has scrolled to is where the page stays.
        stay() { for (const p of this.places) [p[1], p[2]] = [p[0].scrollLeft, p[0].scrollTop]; },

        // Choosing an area. Nothing moves meanwhile, and the page is scrolled from outside, so that the area can be measured on it.
        hold() {
            const r = this.start(true);
            if (!this.still) {
                this.still = [...document.getAnimations().filter(a => a.playState === 'running'), ...[...all(document)].filter(e => e instanceof HTMLVideoElement && !e.paused)];
                for (const one of this.still) one.pause();
            }
            return [...r, ...this.offset()];
        },
        to(x, y) {
            this.scroller.scrollTo({ left: x - this.inner[0], top: y - this.inner[1], behavior: 'instant' });
            this.stay();
            return [...this.measure(), ...this.offset()];
        },
        start(whole) {
            this.keep(root());
            this.whole = whole;
            let s = root(), target;
            const width = innerWidth, height = innerHeight;
            if (whole) {
                this.el = this.leaf = null;
                // Web apps often scroll a part of the page instead.
                if (s.scrollHeight <= s.clientHeight + 1) {
                    let most = width * height / 2;
                    for (const e of all(document)) {
                        if (e.scrollHeight <= e.clientHeight + 1 || e.clientWidth * e.clientHeight <= most || !scrolls(e)) continue;
                        [s, most] = [e, e.clientWidth * e.clientHeight];
                    }
                }
            } else {
                const r = this.el?.isConnected && this.el.getBoundingClientRect();
                if (!r || r.width < 1 || r.height < 1) return null;
                // Something fixed has no place in the page to scroll to.
                this.stays = false;
                for (let e = this.el; e; e = up(e)) if (/fixed|sticky/.test(getComputedStyle(e).position)) this.stays = true;
                for (let e = up(this.el); e && e !== root() && e !== document.documentElement; e = up(e)) {
                    if (!scrolls(e)) continue;
                    const b = e.getBoundingClientRect();
                    if (r.top < b.top || r.left < b.left || r.bottom > b.bottom || r.right > b.right) s = e;
                    break;
                }
            }
            this.scroller = s;
            const isRoot = s === root();
            if (!isRoot) { this.keep(s); s.scrollIntoView({ block: 'nearest', inline: 'nearest', behavior: 'instant' }); }
            for (const e of new Set([document.documentElement, s])) this.set(e, 'scroll-snap-type', 'none');
            // Where the scroller is seen, and how much of it.
            const b = isRoot ? null : s.getBoundingClientRect(), [w, h] = this.view();
            const left = isRoot ? 0 : b.left + s.clientLeft, top = isRoot ? 0 : b.top + s.clientTop;
            this.origin = [Math.max(0, left), Math.max(0, top)];
            this.inner = [this.origin[0] - left, this.origin[1] - top];
            this.size = [Math.min(w, left + s.clientWidth || w) - this.origin[0], Math.min(h, isRoot ? h : top + s.clientHeight) - this.origin[1]];
            if (isRoot) this.size = [w, h];
            // One that can be seen whole is taken where it is.
            const r = whole ? null : this.el.getBoundingClientRect();
            this.isStill = !whole && (this.stays || isRoot && r.left >= 0 && r.top >= 0 && r.right <= w && r.bottom <= h);
            if (this.isStill) {
                const x = Math.max(0, r.left), y = Math.max(0, r.top);
                [this.origin, this.size] = [[x, y], [Math.min(w, r.right) - x, Math.min(h, r.bottom) - y]];
            }
            return this.measure();
        },
        // What is wanted, measured in the content of what scrolls: x, y, width, height. Then the part that is seen at once.
        measure() {
            const s = this.scroller, [w, h] = this.size, rtl = getComputedStyle(s).direction === 'rtl';
            let r;
            if (this.isStill) r = [0, 0, w, h];
            else if (this.whole) {
                const clips = e => /hidden|clip/.test(getComputedStyle(e).overflowX);
                const wide = s === root() && (clips(document.documentElement) || document.body && clips(document.body)) ? s.clientWidth : s.scrollWidth;
                r = [rtl ? s.clientWidth - wide : 0, 0, Math.max(wide, 1), Math.max(s.scrollHeight, 1)];
                if (s === root()) r[2] = Math.max(r[2], w), r[3] = Math.max(r[3], h);
            } else {
                const e = this.el.getBoundingClientRect(), [x, y] = this.offset();
                r = [e.left - this.origin[0] + x, e.top - this.origin[1] + y, e.width, e.height];
            }
            return [...r, ...this.origin, w, h];
        },
        offset() { const s = this.scroller; return this.isStill ? [0, 0] : [s.scrollLeft + this.inner[0], s.scrollTop + this.inner[1]]; },
        // Answers with the place it got to, which at the end is not the one asked for.
        async go(x, y, first, last, patience) {
            if (!this.isStill) {
                this.scroller.scrollTo({ left: x - this.inner[0], top: y - this.inner[1], behavior: 'instant' });
                await frames();
            }
            // It may have ended while this waited, and then the page is to be left alone.
            if (globalThis.shot !== this) return null;
            this.calm(first, last);
            if (patience) {
                const near = [...document.images].filter(i => { const r = i.getBoundingClientRect(); return !i.complete && r.bottom > 0 && r.top < innerHeight; });
                const loaded = near.map(i => new Promise(done => { i.addEventListener('load', done, { once: true }); i.addEventListener('error', done, { once: true }); }));
                if (loaded.length) await Promise.race([Promise.all(loaded), sleep(patience)]);
            }
            await frames();
            return globalThis.shot === this ? this.offset() : null;
        },
        // What sticks goes to its natural place. What is fixed is shown once: at the start, or at the end if it is at the bottom.
        calm(first, last) {
            if (this.whole ? first && last : this.stays) return;
            for (const e of all(document)) {
                if (this.el && (holds(e, this.el) || holds(this.el, e))) continue;
                const c = getComputedStyle(e);
                if (c.position === 'sticky') {
                    this.set(e, 'position', 'relative');
                    for (const side of ['top', 'right', 'bottom', 'left']) this.set(e, side, 'auto');
                } else if (c.position === 'fixed') {
                    if (!this.fixed.has(e)) {
                        const r = e.getBoundingClientRect(), covers = r.width >= innerWidth - 20 && r.height >= innerHeight - 20;
                        // A background belongs behind every part.
                        this.fixed.set(e, covers && c.zIndex < 0 ? 'always' : !covers && r.top + r.height / 2 > innerHeight / 2 ? 'last' : 'first');
                    }
                    const when = this.fixed.get(e);
                    if (when === 'always') continue;
                    const isSeen = this.whole && (when === 'first' ? first : last);
                    this.set(e, 'transition', 'none');
                    if (isSeen) this.put(e, 'opacity'); else this.set(e, 'opacity', '0');
                }
            }
        },
        put(e, name) { const old = this.undo.get(e)?.old[name]; if (old) old[0] ? e.style.setProperty(name, ...old) : e.style.removeProperty(name); },
        end() {
            for (const [e, { had, old }] of this.undo) {
                for (const name in old) this.put(e, name);
                // Asked for first, or WebKit writes an empty one afterwards.
                if (!had && !e.getAttribute('style')) e.removeAttribute('style');
            }
            for (const [e, x, y] of this.places.reverse()) e.scrollTo({ left: x, top: y, behavior: 'instant' });
            for (const one of this.still ?? []) one.play()?.catch(() => {});
            delete globalThis.shot;
        },
    };
    """

    static func install(in view: WKWebView) async -> Bool { (try? await view.callAsyncJavaScript(script + "\nreturn true", contentWorld: world)) != nil }
    /// Numbers from one of the functions above, or nothing if the page has none, or is another page by now.
    static func ask(_ view: WKWebView, _ call: String) async -> [CGFloat]? {
        (try? await view.callAsyncJavaScript("return globalThis.shot ? shot.\(call) : null", contentWorld: world) as? [NSNumber])?.map { CGFloat($0.doubleValue) }
    }
    static func end(_ view: WKWebView) { view.callAsyncJavaScript("globalThis.shot?.end()", in: nil, in: world) }
}

/// A picture of any size. Its pixels are in a file that is already deleted, so macOS can write them out instead of keeping
/// them in memory.
nonisolated final class ScreenshotCanvas: @unchecked Sendable {
    let width: Int, height: Int
    private let pixels: UnsafeMutableRawPointer, context: CGContext
    private var bytes: Int { width * height * 4 }

    init?(width: Int, height: Int) {
        (self.width, self.height) = (width, height)
        let size = width * height * 4, path = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString).path
        let file = open(path, O_RDWR | O_CREAT | O_EXCL, 0o600)
        guard size > 0, file >= 0 else { return nil }
        unlink(path)
        defer { close(file) }
        // Asked for at once, because a full disk could only be told by a crash later.
        var room = fstore_t(fst_flags: UInt32(F_ALLOCATEALL), fst_posmode: F_PEOFPOSMODE, fst_offset: 0, fst_length: off_t(size), fst_bytesalloc: 0)
        guard fcntl(file, F_PREALLOCATE, &room) != -1, ftruncate(file, off_t(size)) == 0,
              let pixels = mmap(nil, size, PROT_READ | PROT_WRITE, MAP_SHARED, file, 0), pixels != MAP_FAILED else { return nil }
        guard let context = CGContext(data: pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { munmap(pixels, size); return nil }
        (self.pixels, self.context) = (pixels, context)
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    }
    deinit { munmap(pixels, bytes) }

    /// `rect` is in pixels, from the top.
    func draw(_ image: CGImage, in rect: CGRect) {
        context.interpolationQuality = image.width == Int(rect.width) && image.height == Int(rect.height) ? .none : .high
        context.draw(image, in: CGRect(x: rect.minX, y: CGFloat(height) - rect.maxY, width: rect.width, height: rect.height))
    }
    /// `scale` makes other apps show it at the size it had on the page.
    func write(to file: URL, scale: CGFloat) -> Bool {
        guard let provider = CGDataProvider(dataInfo: nil, data: pixels, size: bytes, releaseData: { _, _, _ in }),
              let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: context.colorSpace!,
                                  bitmapInfo: context.bitmapInfo, provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent),
              let out = CGImageDestinationCreateWithURL(file as CFURL, "public.png" as CFString, 1, nil) else { return false }
        CGImageDestinationAddImage(out, image, [kCGImagePropertyDPIWidth: 72 * scale, kCGImagePropertyDPIHeight: 72 * scale] as CFDictionary)
        return CGImageDestinationFinalize(out)
    }
}
