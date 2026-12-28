// The mod shop's page. Lua (client.lua) sends the menu for the car once, then
// its state after each change: what is previewed, the basket, cash and what
// to say. The page asks Lua to pick, buy, revert and close.
const $ = id => document.getElementById(id)
const ask = (name, data) => ugc.send({ ...data, ask: name })
const list = value => Array.isArray(value) ? value : []
// Lua's tables keyed by slot arrive as objects, or [] when empty.
const keyed = value => value && !Array.isArray(value) ? value : {}

// How long the page waits on an option before putting it on the car: the
// game changes parts slowly, so flipping fast only fits the last one.
const SETTLE_MS = 250
const SHOWN_IN_BASKET = 6
const ROWS_IN_SIGHT = 8
const LEAP = 25           // options Page Up and Page Down pass, in a long list

let menu = { sections: [], car: {} }
let state = { picks: {}, misfits: {}, basket: [] }
let tab = 0, row = 0, view = "front", cursor = 1
let inside = null, outer = 0   // the row whose own rows show (Hood: Style, Material), and its number
let within = 0            // which list of a row with several (rims by style)
let settle = 0
// Lists that change how a group's look, by group: `variants` by up and down (paint
// types, tints, rim layouts), `finishes` as rows picked first (rim color styles).
let variants = {}, finishes = {}
let variant = 1, style = 1     // the ones shown
let settleType = 0
let follow = false             // Lua picks the option (the body's color): show it

function el(tag, props = {}, ...children) {
    const { selected, ...rest } = props
    const node = Object.assign(document.createElement(tag), rest)
    if (tag === "button" && !rest.type) node.type = "button"
    if (selected !== undefined) node.setAttribute("aria-selected", selected)
    node.append(...children)
    return node
}
const key = text => el("span", { className: text.length > 1 ? "key long" : "key", textContent: text })

const section = () => menu.sections[tab] ?? { slots: [] }
// A row of the menu is the lists it holds: one, or a group's. Or it has rows
// of its own (`subs`).
const rows = () => inside ? inside.subs : section().rows ?? []
const lists = () => rows()[row]?.lists ?? []
const listsOf = r => r.subs ? r.subs.flatMap(listsOf) : r.lists ?? []
const slot = () => lists()[within]
// The stance: lists of steps, down and up from how the car came, for the front
// wheels, the rear ones, or both at once.
const dial = () => rows()[row]?.dial
let axle = 0              // 0 both, 1 front, 2 rear
const AXLES = ["Front and rear", "Front wheels", "Rear wheels"]
const twoAxles = () => dial() && lists().length > 1
const mate = () => twoAxles() && axle === 0 ? lists()[1] : null
// The option of `other` with the same step as `s`'s option `i`; 0 if there is none.
function stepOf(s, i, other) {
    if (i === 1) return 1
    const at = other.steps.indexOf(s.steps[i - 2])
    return at < 0 ? 0 : at + 2
}
const mated = i => mate() ? stepOf(slot(), i, mate()) : 0
// Its options from lowest to highest, with "Stock" between down and up.
function places() {
    const s = slot(), all = s.steps.map((by, i) => ({ by, i: i + 2 })).filter(o => !mate() || mated(o.i))
    return [...all.filter(o => o.by < 0), { by: 0, i: 1 }, ...all.filter(o => o.by >= 0)].map(o => o.i)
}
// A stance the car has already counts as picked: "Stock" is as it was made.
const picked = s => keyed(state.picks)[s.id] ?? keyed(state.bases)[s.id] ?? 1
// Whether option `i` is what the car wears. A row's lists share one place on
// the car: it is as it came only when nothing is picked from any of them.
const worn = (s, i) => dial() ? picked(s) === i && (!mate() || picked(mate()) === mated(i)) : i > 1 ? picked(s) === i : lists().every(l => picked(l) === 1)
const misfit = (s, i) => list(keyed(state.misfits)[s.id]).includes(i)

// Showing ------------------------------------------------------------------

function showTabs() {
    const tabs = menu.sections.map((s, i) => el("button", {
        role: "tab", textContent: s.title, selected: i === tab,
        onclick: () => { tab = i; row = 0; front() },
    }))
    $("tabs").replaceChildren(key("Q"), ...tabs, key("E"))
}

function showSlots() {
    const all = rows().map((r, i) => {
        const s = listsOf(r).find(s => picked(s) > 1 && (!r.style || picked(inside.finish) === r.style))
        return el("button", {
            className: "row", role: "option", selected: i === row,
            onclick: () => { row = i; open() },
            onmousemove: () => { if (row !== i) { row = i; markRow() } },
        }, el("span", { textContent: r.label }), ...(s || r.about ? [el("small", { className: s ? "" : "about", textContent: s ? s.options[picked(s) - 1] : r.about })] : []))
    })
    const top = $("slots").scrollTop
    $("slots").replaceChildren(...all)
    $("slots").scrollTop = top
    markRow(true)
}

// The picked row, without drawing the others again.
function markRow(follow) {
    const all = [...$("slots").children]
    all.forEach((r, i) => r.setAttribute("aria-selected", i === row))
    if (follow) all[row]?.scrollIntoView({ block: "nearest" })
    counted($("row-count"), row + 1, all.length)
    $("row-count").hidden = all.length <= ROWS_IN_SIGHT
    fadeRows()
}

// The last row in sight fades while there are more below.
function fadeRows() {
    const box = $("slots")
    box.classList.toggle("more", box.scrollTop + box.clientHeight < box.scrollHeight - 4)
}
$("slots").onscroll = fadeRows

function counted(node, n, of) {
    node.replaceChildren(`${n} `, el("i", { textContent: `/ ${of}` }))
}

function showPart() {
    const s = slot()
    if (!s) return
    const o = s.options[cursor - 1]
    $("crumb").textContent = `${inside ? inside.label : section().title} /`
    $("part-name").textContent = rows()[row].label
    showType()
    $("price").textContent = cursor === 1 ? "" : s.priceText
    $("option").textContent = o
    $("option").classList.toggle("misfit", misfit(s, cursor))
    if (dial()) counted($("index"), places().indexOf(cursor) + 1, places().length)
    else counted($("index"), cursor, s.options.length)
    showGauge()
    showTiles()
}

// What changes apart from the option: a respray's paint type, a bulb's tint. One
// that goes on along with an option (`along`) shows once there is one.
const typesOf = s => variants[s?.group]
const painting = () => view === "part" && !!typesOf(slot()) && (cursor > 1 || !slot().along)
// What to put on along with an option of `s`: slot -> option.
function alongWith(s) {
    if (!s.along) return
    const with_ = {}
    if (typesOf(s)) with_[typesOf(s).id] = Math.max(variant, 2)
    if (finishes[s.group]) with_[finishes[s.group].id] = Math.max(style, 2)
    return with_
}
function readVariant() {
    const s = slot()
    variant = typesOf(s) ? Math.max(picked(typesOf(s)), s.along ? 2 : 1) : 1
}
// Where a stance step lies between the lowest and the highest, and the car's own.
function showGauge() {
    const on = view === "part" && !!dial()
    $("gauge").hidden = !on
    if (!on) return
    const all = places(), at = i => `${all.length > 1 ? 100 * all.indexOf(i) / (all.length - 1) : 0}%`
    $("gauge-stock").style.left = at(1)
    $("gauge-at").style.left = at(cursor)
}
function showType() {
    $("type").hidden = !painting() && !(view === "part" && twoAxles())
    if (view === "part" && twoAxles()) $("type-name").textContent = AXLES[axle]
    const types = typesOf(slot())
    // How swatches shine goes by the paint types' order; the last rim style is metal.
    // How swatches shine goes by the paint types' order; the last rim style is
    // metal, like their last.
    const shine = inside?.finish ? (style > 7 ? 10 : style - 1) : types?.id === "painttype" ? Math.max(variant - 1, 1) : ""
    $("menu").dataset.paint = view === "part" ? shine : ""
    if (painting()) $("type-name").textContent = variant > 1 ? types.options[variant - 1] : `${types.variant[1]} as it came`
}

function goAxle(by) {
    clearTimeout(settle)
    axle = (axle + by + 3) % 3
    within = axle === 2 ? 1 : 0
    cursor = picked(slot())
    if (!places().includes(cursor)) cursor = 1
    show()
    ask("look", { slot: slot().id })
}

function goType(by) {
    if (view === "part" && twoAxles()) return goAxle(by)
    if (!painting()) return
    const types = typesOf(slot())
    const n = types.options.length - 1
    variant = variant > 1 ? (variant - 2 + by + n) % n + 2 : by > 0 ? 2 : n + 1
    showType()
    showKeys()
    clearTimeout(settleType)
    settleType = setTimeout(() => {
        if (picked(types) !== variant) ask("pick", { slot: types.id, option: variant })
    }, SETTLE_MS)
}
$("type").onclick = () => goType(1)

// The lists of a row with several, as tabs along the bottom. They slide so the
// picked one stays in the middle, where there are more than fit.
let strip = null, stripFor = null
function showLists() {
    const several = view === "part" && lists().length > 1 && !dial()
    $("menu").classList.toggle("lists", several)
    if (!several) {
        strip = stripFor = null
        $("lists").replaceChildren()
        return
    }
    const fresh = stripFor !== rows()[row]
    if (fresh) {
        stripFor = rows()[row]
        strip = el("div", { className: "strip" }, el("div", { className: "track" }, ...lists().map((s, i) => el("button", {
            role: "tab", textContent: s.label, onclick: () => goList(i),
        }))))
        $("lists").replaceChildren(key("Q"), strip, key("E"))
    }
    const tabs = [...strip.firstChild.children]
    const was = tabs.findIndex(t => t.getAttribute("aria-selected") === "true")
    tabs.forEach((t, i) => t.setAttribute("aria-selected", i === within))
    // From the last round to the first it jumps: sliding past all takes too long.
    if (was !== within) centreStrip(!fresh && Math.abs(was - within) < tabs.length - 1)
}

const centreStrip = slide => slideTo(strip, within, slide)

// Slides the track in `box` so its child `i` is in the middle, or as near as
// the ends allow.
function slideTo(box, i, slide) {
    const track = box?.firstChild, t = track?.children[i]
    if (!t) return
    const room = box.clientWidth, all = track.offsetWidth, most = Math.max(0, all - room)
    const to = Math.max(0, Math.min(most, t.offsetLeft - (room - t.offsetWidth) / 2))
    track.classList.toggle("slide", slide)
    track.style.transform = `translateX(${-to}px)`
    // An end fades while there are more past it.
    box.classList.toggle("before", to > 1)
    box.classList.toggle("after", to < most - 1)
    return { from: to / all, part: Math.min(1, room / all) }
}

// Materials show as swatches, drawn after what their name says: the game's own
// pictures stay the game's. One we can't place shows its name.
const COLOURS = { black: "#1c1c1f", white: "#ececec", gray: "#77777c", red: "#b3161c", orange: "#e0640f", yellow: "#e5bd12", lime: "#8ccf1d", green: "#1c8a3a",
    blue: "#1d4fc4", cyan: "#19c3e6", mint: "#7df0b8", teal: "#12929c", purple: "#6a2bb5", violet: "#8a4be8", pink: "#e0559c", gold: "#c99a3a", chrome: "#c9ced6", copper: "#b5693c", brass: "#b8963f", steel: "#92969c", galvanized: "#8d9499" }
function swatch(name) {
    const words = name.toLowerCase().split(/[^a-z0-9]+/), says = w => words.includes(w)
    if (says("painted") || (says("body") && says("color"))) return ["", "#ffffff"]
    if (says("carbon")) {
        const weave = says("forged") ? "forged" : says("plain") ? "plain" : "twill"
        return [`${weave}${says("large") ? " large" : ""}${says("gloss") ? " sheen" : ""}`]
    }
    if (says("rose")) return ["metal", "#c98a78"]
    const colour = Object.keys(COLOURS).reverse().find(says)
    if (!colour) return ["word"]
    const metal = ["anodized", "metal", "gold", "chrome", "copper", "brass", "steel", "galvanized"].some(says)
    return [metal ? "metal" : says("gloss") || says("shiny") ? "gloss" : "", says("galvanized") && says("black") ? "#3a3d40" : COLOURS[colour]]
}

let shelf = null, shelfFor = "", shelfAt = 0
function showTiles() {
    const s = view === "part" && slot()?.tiles ? slot() : null
    $("menu").classList.toggle("tiled", !!s)
    if (!s) {
        shelf = null
        shelfFor = ""
        $("tiles").replaceChildren()
        return
    }
    const wanted = JSON.stringify([s.id, s.options])
    const fresh = shelfFor !== wanted
    if (fresh) {
        shelfFor = wanted
        const tiles = s.options.map((name, i) => {
            const [look, colour] = !i ? ["word"] : s.looks ? ["gloss", s.looks[i - 1]] : swatch(name)
            const tile = el("button", { role: "option", ariaLabel: name, onclick: () => go(i + 1) })
            tile.dataset.look = `tile ${look}`
            if (look === "word") tile.textContent = name
            tile.append(el("i"))
            const [a, b] = (colour ?? "").split("/")
            if (a) tile.style.setProperty("--a", a)
            // Two at once: front windows and back windows.
            if (b) { tile.style.setProperty("--b", b); tile.dataset.look = "tile halves" }
            return tile
        })
        shelf = el("div", { className: "shelf" }, el("div", { className: "track" }, ...tiles))
        $("tiles").replaceChildren(shelf, el("div", { className: "bar" }, el("i")))
    }
    [...shelf.firstChild.children].forEach((t, i) => {
        t.className = `${t.dataset.look}${worn(s, i + 1) ? " on" : ""}${misfit(s, i + 1) ? " misfit" : ""}`
        t.setAttribute("aria-selected", i + 1 === cursor)
    })
    if (fresh || shelfAt !== cursor) moveShelf(!fresh)
    shelfAt = cursor
}

function moveShelf(slide) {
    const at = slideTo(shelf, cursor - 1, slide)
    const bar = $("tiles").querySelector(".bar i")
    if (!at || !bar) return
    bar.parentNode.hidden = at.part >= 1
    bar.style.width = `${at.part * 100}%`
    bar.style.marginLeft = `${at.from * 100}%`
}
addEventListener("resize", () => { centreStrip(false); moveShelf(false) })
$("tiles").addEventListener("wheel", event => {
    if (event.deltaY) go(cursor + Math.sign(event.deltaY))
}, { passive: true })
$("lists").addEventListener("wheel", event => {
    if (event.deltaY) goList(within + Math.sign(event.deltaY))
}, { passive: true })

function showCard() {
    $("brand").textContent = menu.car.brand || menu.car.kind || ""
    $("watermark").textContent = menu.car.brand || ""
    $("car-name").textContent = menu.car.label || "This vehicle"
    const basket = list(state.basket)
    const lines = basket.slice(0, SHOWN_IN_BASKET).map(b =>
        el("div", { className: "line" }, el("span", { textContent: b.slot }), el("b", { textContent: b.label })))
    if (basket.length > SHOWN_IN_BASKET) {
        lines.push(el("div", { className: "line" }, el("span", { textContent: `And ${basket.length - SHOWN_IN_BASKET} more` }), el("b")))
    }
    if (basket.length) lines.push(el("div", { className: "line total" }, el("span", { textContent: "Basket" }), el("b", { textContent: state.totalText || "Free" })))
    $("basket").replaceChildren(...lines)
    $("cash").textContent = state.cashText || ""
    $("views").replaceChildren(...(state.view ? [
        el("span", { className: state.view === "outside" ? "on" : "" }),
        el("span", { className: state.view === "inside" ? "on" : "" }),
        el("button", { className: "key", textContent: "C", ariaLabel: "Switch view", onclick: switchView }),
    ] : []))
}

function showKeys() {
    const keys = view === "part"
        ? [...(twoAxles() ? [["Wheels", "W S", () => goAxle(1)]] : []), ...(painting() ? [[`${typesOf(slot()).variant[1]} (${variant > 1 ? variant - 1 : "–"}/${typesOf(slot()).options.length - 1})`, "W S", () => goType(1)]] : []), ...(finishes[slot()?.group] ? [["Match body color", "Space", matchBody]] : []), ...(slot()?.options.length > LEAP ? [[`Skip ${LEAP}`, "PgUp PgDn", null]] : []), ["Restore", "R", revert], [menu.pay === "cash" ? "Buy" : "Apply", "B", buy], ["Back", "Esc", back]]
        : [["Restore", "R", revert], [menu.pay === "cash" ? "Buy" : "Apply", "B", buy], ["Select", "Enter", open], inside ? ["Back", "Esc", back] : ["Exit", "Esc", close]]
    // The camera's keys, when the game gave the shop one (camera.lua).
    if (state.view) {
        const cam = [["Look", "Drag", null]]
        if (state.view === "outside") cam.splice(1, 0, ["Zoom", "Scroll", null])
        keys.unshift(...cam)
    }
    document.body.classList.toggle("can-turn", !!state.view)
    const empty = !list(state.basket).length
    // Without an action it's a hint how to do something with the mouse or
    // keys, not a button: shown as plain text.
    $("keys").replaceChildren(...keys.map(([label, k, act]) => act
        ? el("button", { onclick: () => act(), disabled: empty && (k === "B" || k === "R") }, el("span", { textContent: label }), key(k))
        : el("span", { className: "hint" }, el("span", { textContent: label }), key(k))))
}

function showStatus() {
    let text = state.said || "", bad = state.bad === true
    if (state.busy) text = "Fitting…"
    else if (!text && view === "part") {
        const s = slot()
        if (s && misfit(s, cursor)) [text, bad] = ["Doesn't fit this car", true]
        else if (s && dial() && worn(s, cursor) && ![s, mate()].some(l => l && keyed(state.picks)[l.id])) text = "On the car now"
        else if (s && (cursor > 1 || dial()) && worn(s, cursor)) text = "In your basket, on the car now"
        else if (s && cursor === 1 && worn(s, 1)) text = "As the car came in"
    }
    $("foot").classList.toggle("empty", !text && view === "front")
    $("status").textContent = text
    $("status").classList.toggle("bad", bad)
}

function show() {
    $("front").hidden = view !== "front"
    $("part").hidden = view !== "part"
    $("menu").classList.toggle("inside", !!inside)
    $("tabs").hidden = !!inside
    $("up").textContent = inside ? `${section().title} /` : ""
    $("up").hidden = !inside
    $("title").textContent = inside ? inside.label : "Mod shop"
    showTabs()
    if (view === "front") showSlots()
    else showPart()
    showTiles()
    showLists()
    showCard()
    showKeys()
    showStatus()
}

// Doing --------------------------------------------------------------------

function open() {
    const r = rows()[row]
    if (!r) return
    if (r.act) return void (state.busy || ask(r.act, { what: r.what }))
    // A group whose styles are picked first: each opens the same lists.
    const styles = !inside && finishes[r.group]
    if (r.subs || styles) {
        inside = styles ? { label: r.label, finish: styles, subs: styles.options.slice(1).map((label, i) => ({ label, lists: r.lists, style: i + 2 })) } : r
        outer = row
        row = styles ? Math.max(0, picked(styles) - 2) : 0
        show()
        ask("look", { slot: listsOf(r)[0].id })
        return
    }
    // The list with something picked from it, else the first.
    within = Math.max(0, lists().findIndex(s => picked(s) > 1))
    view = "part"
    if (r.dial) {
        // Both, unless one was changed alone.
        const [f, b] = r.lists
        axle = 0
        within = 0
        if (b && picked(b) !== stepOf(f, picked(f), b)) axle = picked(f) > 1 ? 1 : 2
        within = axle === 2 ? 1 : 0
    }
    cursor = picked(slot())
    readVariant()
    if (r.style) {
        style = r.style
        const styles = inside.finish
        // With a color on, the style changes at once; else it goes on with one.
        if (lists().some(s => picked(s) > 1) && picked(styles) !== style) ask("pick", { slot: styles.id, option: style })
    }
    show()
    ask("look", { slot: slot().id })
}

// One level up: from a part to its list, and from a row's own rows to the
// front page, which takes the camera back.
function back() {
    if (view === "part" && inside) {
        clearTimeout(settle)
        within = 0
        view = "front"
        show()
    } else {
        if (inside) row = outer
        front()
    }
}

function front() {
    clearTimeout(settle)
    const away = view === "part" || inside
    inside = null
    within = 0
    view = "front"
    show()
    if (away) ask("look")
}

function goList(i) {
    clearTimeout(settle)
    const n = lists().length
    within = (i + n) % n
    cursor = picked(slot())
    show()
}

// Shows option `i` and, once the player stops on it, puts it on the car.
function go(i) {
    const s = slot()
    if (!s) return
    cursor = Math.max(1, Math.min(s.options.length, i))
    showPart()
    showStatus()
    clearTimeout(settle)
    settle = setTimeout(() => {
        if (dial()) {
            const picks = { [s.id]: cursor }
            if (mate()) picks[mate().id] = mated(cursor)
            if (!worn(s, cursor) && !misfit(s, cursor)) ask("stance", { picks })
        } else if (!worn(s, cursor) && !misfit(s, cursor)) ask("pick", { slot: s.id, option: cursor, along: alongWith(s) })
    }, SETTLE_MS)
}

// By places in the list, which for the stance aren't in the options' order.
function move(by) {
    if (view !== "part" || !slot()) return
    if (!dial()) return go(cursor + by)
    const all = places()
    go(all[Math.max(0, Math.min(all.length - 1, all.indexOf(cursor) + by))])
}

function matchBody() {
    const s = slot()
    if (view !== "part" || !finishes[s?.group]) return
    clearTimeout(settle)
    follow = true
    ask("match", { along: alongWith(s) })
}

const buy = () => list(state.basket).length && ask("buy")
// All of the basket, from the list or from inside a part: then the page goes back
// to what the car has.
let restoring = false
function revert() {
    clearTimeout(settle)
    clearTimeout(settleType)
    if (list(state.basket).length) {
        restoring = true
        ask("revert")
    } else if (view === "part") {
        cursor = picked(slot())
        show()
    }
}
const close = () => ask("close")
const switchView = () => state.view && ask("view")

$("prev").onclick = () => move(-1)
$("next").onclick = () => move(1)

function moveTab(by) {
    const n = menu.sections.length
    if (!n) return
    tab = (tab + by + n) % n
    row = 0
    front()
}

function moveRow(by) {
    const n = rows().length
    if (!n) return
    row = (row + by + n) % n
    markRow(true)
}

const step = by => view === "part" && lists().length > 1 && !dial() ? goList(within + by) : moveTab(by)

// Esc closes as the key comes up, so the game never sees it go down.
let closing = false
addEventListener("keydown", event => {
    const k = event.key.toLowerCase()
    const front = view === "front"
    const acts = {
        q: () => step(-1), e: () => step(1),
        w: () => front ? moveRow(-1) : goType(-1), arrowup: () => front ? moveRow(-1) : goType(-1),
        s: () => front ? moveRow(1) : goType(1), arrowdown: () => front ? moveRow(1) : goType(1),
        a: () => move(-1), arrowleft: () => move(-1), d: () => move(1), arrowright: () => move(1),
        pageup: () => move(-LEAP), pagedown: () => move(LEAP),
        enter: () => front ? open() : back(),
        backspace: () => (!front || inside) && back(),
        " ": matchBody, b: buy, r: revert, c: switchView,
    }
    if (k === "escape") {
        event.preventDefault()
        if (!front || inside) back()
        else if (!event.repeat) closing = true
        return
    }
    if (acts[k]) {
        event.preventDefault()
        acts[k]()
    }
})
addEventListener("keyup", event => {
    if (event.key === "Escape" && closing) {
        closing = false
        close()
    }
})

// The camera ----------------------------------------------------------------
// Dragging on the open screen (not the menu, card or keys) turns it, sent at
// most every TURN_MS; the wheel there zooms.

const TURN_MS = 33
let turning = null, turned = { dx: 0, dy: 0 }, turnTimer = 0
const onScreen = target => target === document.body || target === document.documentElement

function sendTurn() {
    turnTimer = 0
    if (turned.dx || turned.dy) ask("turn", turned)
    turned = { dx: 0, dy: 0 }
}

addEventListener("pointerdown", event => {
    if (!state.view || event.button !== 0 || !onScreen(event.target)) return
    turning = event.pointerId
    document.body.setPointerCapture(event.pointerId)
    document.body.classList.add("turning")
})
addEventListener("pointermove", event => {
    if (event.pointerId !== turning) return
    turned.dx += event.movementX
    turned.dy += event.movementY
    if (!turnTimer) turnTimer = setTimeout(sendTurn, TURN_MS)
})
for (const end of ["pointerup", "pointercancel"]) {
    addEventListener(end, event => {
        if (event.pointerId !== turning) return
        turning = null
        document.body.classList.remove("turning")
    })
}
addEventListener("wheel", event => {
    if (state.view && onScreen(event.target) && event.deltaY) ask("zoom", { by: Math.sign(event.deltaY) })
}, { passive: true })

// All a list's options: the named, then those the game has no name for, which
// come as a count.
function fill(s) {
    if (s.dial) {
        const [down, up] = s.dial.says
        s.steps = list(s.steps)
        s.options = ["Stock", ...s.steps.map(by => by ? `${by < 0 ? down : up} ${Math.abs(by)}` : "Stock")]
        return
    }
    s.options = [...s.named]
    for (let n = 1; n <= (s.numbered ?? 0); n++) s.options.push(`${s.numberedAs} ${n}`)
}

const told = {
    menu(data) {
        menu = { sections: list(data.sections), car: data.car ?? {}, pay: data.pay }
        variants = {}; finishes = {}
        for (const section of menu.sections) {
            section.rows = []
            for (const s of section.slots) {
                if (s.act) {
                    section.rows.push({ label: s.label, about: s.about, act: s.act, what: s.what, lists: [] })
                    continue
                }
                s.named = list(s.options)
                fill(s)
                if (s.variant || s.finish) {
                    if (s.options.length > 1) (s.variant ? variants : finishes)[s.variant?.[0] ?? s.finish] = s
                    continue
                }
                const last = section.rows.at(-1)
                if (s.dial) {
                    if (last?.dial?.title === s.dial.title) last.lists.push(s)
                    else section.rows.push({ label: s.dial.title, dial: s.dial, lists: [s] })
                    continue
                }
                if (s.under) {
                    const sub = { label: s.as, lists: [s] }
                    if (last?.under === s.under) last.subs.push(sub)
                    else section.rows.push({ label: s.under, under: s.under, subs: [sub] })
                } else if (s.group && last?.group === s.group) last.lists.push(s)
                else section.rows.push({ label: s.group || s.label, group: s.group, lists: [s] })
            }
            // A row with one of its own opens that at once.
            section.rows = section.rows.map(r => r.subs?.length === 1 ? { label: r.label, lists: r.subs[0].lists } : r)
        }
        tab = 0; row = 0; within = 0; inside = null; view = "front"
        show()
    },
    // More of a long list's names, from number `from`.
    options(data) {
        const s = menu.sections.flatMap(section => section.slots).find(s => s.id === data.slot)
        if (!s) return
        s.named.splice(data.from - 1, Infinity, ...list(data.options))
        fill(s)
        show()
    },
    state(data) {
        state = data
        if (restoring && !state.busy && !list(state.basket).length) {
            restoring = false
            if (view === "part") {
                cursor = picked(slot())
                readVariant()
            }
        }
        if (follow && !state.busy) {
            follow = false
            const at = lists().findIndex(s => picked(s) > 1)
            if (view === "part" && at >= 0) { within = at; cursor = picked(slot()) }
        }
        show()
    },
}

// Last: what Lua sent while the page loaded arrives at once.
ugc.onMessage(data => told[data.type]?.(data))
