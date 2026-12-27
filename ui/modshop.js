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
const SHOWN_IN_BASKET = 5

let menu = { sections: [], car: {} }
let state = { picks: {}, misfits: {}, basket: [] }
let tab = 0, row = 0, view = "front", cursor = 1
let settle = 0
let group = null
let filter = "All"
let activeSlot = null

function el(tag, props = {}, ...children) {
    const { selected, ...rest } = props
    const node = Object.assign(document.createElement(tag), rest)
    if (tag === "button" && !rest.type) node.type = "button"
    if (selected !== undefined) node.setAttribute("aria-selected", selected)
    node.append(...children)
    return node
}
const key = text => el("span", { className: "key", textContent: text })

const count = (n, what) => `${n} ${what}${n === 1 ? "" : "s"}`
const section = () => menu.sections[tab] ?? { slots: [] }
const available = s => s.options.map((_, i) => i + 1).filter(i => !misfit(s, i))
const hasChoices = s => s.kit || available(s).some(i => i > 1)
const rimSlots = () => section().slots.filter(s => s.cat === "rims" && hasChoices(s))
function rows() {
    const slots = section().slots.filter(hasChoices)
    if (group) return slots.filter(s => s.group === group)
    const result = []
    const seen = new Set()
    for (const s of slots) {
        if (slots.some(other => other.second === s.cat)) continue
        if (s.cat === "rims") {
            if (!seen.has("rims")) result.push({ folder: "rims", label: "Rim style", options: rimSlots() })
            seen.add("rims")
        } else if (s.group) {
            if (seen.has(s.group)) continue
            const children = slots.filter(other => other.group === s.group)
            result.push(children.length === 1 ? { ...s, label: s.groupTitle } : { folder: s.group, label: s.groupTitle, options: children })
            seen.add(s.group)
        } else result.push(s)
    }
    return result
}
const slot = () => view === "part" ? activeSlot : rows()[row]
const picked = s => keyed(state.picks)[s.id] ?? 1
// The rim styles are one set of rims: "as it came" is on the car only when no
// other style is picked.
const onCar = (s, i) => picked(s) === i && !(i === 1 && s.cat === "rims" && rimSlots().some(r => picked(r) > 1))
// The choice made on this slot's page with the up and down arrows: rim size on
// the rims' page, paint type on the paint's.
const secondOf = s => s?.second ? section().slots.find(other => other.cat === s.second && hasChoices(other)) : undefined
const misfit = (s, i) => list(keyed(state.misfits)[s.id]).includes(i)

// Showing ------------------------------------------------------------------

function showTabs() {
    const tabs = menu.sections.map((s, i) => el("button", {
        role: "tab", textContent: s.title, selected: i === tab,
        onclick: () => { tab = i; row = 0; group = null; activeSlot = null; view = "front"; show() },
    }))
    $("tabs").replaceChildren(key("Q"), ...tabs, key("E"))
}

function showSlots() {
    $("group-title").hidden = !group
    $("group-title").textContent = group ? `${section().title} / ${section().slots.find(s => s.group === group)?.groupTitle || ""}` : ""
    let visible = rows()
    if (group && !visible.length) {
        group = null
        $("group-title").hidden = true
        visible = rows()
    }
    row = Math.max(0, Math.min(row, visible.length - 1))
    const items = visible.map((s, i) => {
        const now = s.folder ? Math.max(...s.options.map(picked)) : picked(s)
        const note = s.folder && now > 1 ? "Pending" : s.folder ? s.folder === "rims" ? count(s.options.length, "style") : `${s.options.length} categories` : s.kit ? count(s.options.length, "variant") : now > 1 ? "Pending" : count(available(s).length - 1, "option")
        const small = el("small", { textContent: note, className: now > 1 ? "on" : "" })
        return el("button", {
            className: "row", role: "option", selected: i === row,
            onclick: () => { row = i; open() },
            onmouseenter: () => {
                row = i
                Array.from($("slots").children).forEach((node, index) => node.setAttribute("aria-selected", index === row))
            },
        }, el("span", { textContent: group ? s.childLabel || s.label : s.label }), small, el("span", {className: "chevron", textContent: "›"}))
    })
    $("slots").replaceChildren(...items)
    $("slots").children[row]?.scrollIntoView({ block: "nearest" })
}

// Tyres go by their use, other parts by their style: the name less its number.
const STYLED = ["steering", "seats", "brakes"]
function family(label, cat) {
    // Options from extras.lua bring their tab along: see familyOf.
    if (label === "As it came") return "Original"
    if (cat !== "tyres") return label.replace(/\s*\d+$/, "") || label
    if (/^Rally/.test(label)) return "Rally"
    if (/^Off-road/.test(label)) return "All-terrain"
    if (/^(Mud|Monster)/.test(label)) return "Extreme"
    if (/^(Race|Track|Drift|Drag|Vintage drag)/.test(label)) return "Competition"
    if (/^(Muscle|Lowrider|Vintage)/.test(label)) return "Classic"
    if (/^(Truck|Dump|Tractor|Motorbike)/.test(label)) return "Specialty"
    return "Road"
}

function optionIndices(s) {
    return available(s).filter(i => filter === "All" || familyOf(s, i) === filter)
}

function families(s) {
    return ["All", ...new Set(available(s).slice(1).map(i => familyOf(s, i)).filter(name => name !== "Original"))]
}

// A style with a single part isn't worth a tab of its own.
function familyOf(s, i) {
    if (s.tabs) return s.tabs[(s.tabOf[i - 1] ?? 0) - 1] ?? "Original"
    const name = family(s.options[i - 1], s.cat)
    if (s.cat === "tyres" || i === 1) return name
    return s.options.filter(o => family(o, s.cat) === name).length > 1 ? name : "Other"
}

// Whether the part's options are split into families to flip between.
function filtered(s) {
    if (s.tabs) return s.tabs.length > 1
    const n = STYLED.includes(s.cat) ? families(s).length : 0
    return n > 3 && n <= 14
}

function selectFilter(name) {
    flushPick()
    filter = name
    const indices = optionIndices(slot())
    go(indices.includes(cursor) ? cursor : indices[0])
}

function showPart() {
    const s = slot()
    if (!s) return
    if (!filtered(s) || !families(s).includes(filter)) filter = "All"
    const indices = optionIndices(s)
    if (!indices.includes(cursor)) cursor = indices.includes(picked(s)) ? picked(s) : indices[0]
    const o = s.options[cursor - 1]
    $("crumb").textContent = `${group ? s.groupTitle : section().title} /`
    $("part-name").textContent = s.cat === "rims" ? "Rim style" : group ? s.childLabel || s.label : s.label
    const fitted = onCar(s, cursor)
    $("price-now").textContent = s.kit ? s.priceText : cursor === 1 ? (fitted ? "Fitted" : "Original") : s.priceText
    $("option").textContent = o
    $("option").classList.toggle("misfit", misfit(s, cursor))
    $("index").textContent = `${indices.indexOf(cursor) + 1} / ${indices.length}`
    $("price").title = !s.kit && fitted ? "On the car now" : ""
    const active = indices.indexOf(cursor)
    const start = Math.max(0, Math.min(active - 2, indices.length - 5))
    $("filters").hidden = s.cat !== "rims" && !filtered(s)
    $("filters").replaceChildren(...(s.cat === "rims" ? rimSlots().map(style =>
        el("button", { role: "tab", selected: style.id === s.id, textContent: style.label, onclick: () => selectRim(style) }))
        : !filtered(s) ? [] : families(s).map(name => el("button", { role: "tab", selected: name === filter, textContent: name, onclick: () => selectFilter(name) }))))
    const size = secondOf(s)
    $("secondary").hidden = !size
    $("secondary").replaceChildren(...(size ? [
        el("button", { textContent: "−", ariaLabel: `Previous ${size.label}`, onclick: () => stepSize(-1), disabled: !!state.busy }),
        el("span", { textContent: `${size.label}: ${size.options[picked(size) - 1]}` }),
        el("button", { textContent: "+", ariaLabel: `Next ${size.label}`, onclick: () => stepSize(1), disabled: !!state.busy }),
        ...(picked(size) > 1 ? [el("button", { textContent: "Reset", onclick: () => ask("pick", { slot: size.id, option: 1 }), disabled: !!state.busy })] : []),
    ] : []))
    $("choices").replaceChildren(...indices.slice(start, start + 5).map(index => {
        const label = s.options[index - 1]
        const status = s.kit ? (s.engines?.[index - 1] || s.priceText) : misfit(s, index) ? "Unavailable" : onCar(s, index) ? (index === 1 ? "Original" : "Pending") : index === 1 ? "Original" : s.priceText
        const colour = s.swatches?.[index] ?? s.swatches?.[String(index)]
        const swatch = colour && el("span", { className: "swatch" })
        if (swatch) swatch.style.backgroundColor = `#${colour}`
        return el("button", { className: "choice", role: "option", selected: index === cursor,
            onclick: () => go(index) },
            ...(swatch ? [swatch] : []),
            el("span", { className: "choice-label", textContent: label }),
            el("small", { textContent: status }))
    }))
}

function showCard() {
    $("brand").textContent = menu.car.brand || menu.car.kind || ""
    $("watermark").textContent = menu.car.brand || ""
    $("car-name").textContent = menu.car.label || "This vehicle"
    // The bar is the car as it is now, the tick the model's stock rating, and
    // the difference is from how the car came in. Models we have no figures
    // for show their stock ratings only.
    const stock = list(menu.car.ratings)
    const live = list(state.specs?.ratings)
    const ratings = live.length === 7 ? live : stock
    const before = live.length === 7 ? list(state.specs?.ratingsBefore) : []
    const change = (index, digits) => {
        const by = before.length === 7 ? Number(ratings[index]) - Number(before[index]) : 0
        return Math.abs(by) < 0.05 ? null : el("i", { className: by > 0 ? "up" : "down", textContent: `${by > 0 ? "+" : "−"}${Math.abs(by).toFixed(digits)}` })
    }
    const number = (index, digits) => el("b", {}, ...[change(index, digits), el("span", { textContent: Number(ratings[index]).toFixed(digits) })].filter(Boolean))
    $("ratings").hidden = ratings.length !== 7
    const metrics = ["Speed", "Acceleration", "Asphalt handling", "Off-road handling", "Strength"]
    $("ratings").replaceChildren(
        el("h2", { className: "card-heading", textContent: live.length === 7 ? "Performance" : "Stock performance" }),
        ...metrics.map((label, index) => {
            const value = Number(ratings[index])
            const track = el("progress", { className: "rating-bar", max: 10, value: Math.max(0, Math.min(10, value || 0)) })
            track.setAttribute("aria-label", label)
            const tick = el("span", { className: "rating-stock", title: "Stock" })
            tick.style.left = `${Math.max(0, Math.min(10, Number(stock[index]) || 0)) * 10}%`
            return el("div", { className: "rating" },
                el("div", { className: "rating-label" }, el("span", { textContent: label }), number(index, 1)),
                el("div", { className: "rating-track" }, track, tick))
        }),
        el("div", { className: "rating-totals" },
            el("div", {}, el("span", { textContent: "Asphalt rating" }), number(5, 0)),
            el("div", {}, el("span", { textContent: "Off-road rating" }), number(6, 0))))
    const specs = [["Vehicle type", (menu.car.kind || "Unknown").replaceAll("_", " ")]]
    if (state.specs?.seats) specs.push(["Seats", String(state.specs.seats)])
    if (state.specs?.speed) {
        const delta = state.specs.speed - state.specs.originalSpeed
        specs.push(["Est. top speed", `${state.specs.speed} km/h${delta ? ` (${delta > 0 ? "+" : ""}${delta})` : ""}`])
    }
    if (Number.isFinite(state.specs?.engineHealth)) specs.push(["Engine condition", `${state.specs.engineHealth}%`])
    if (Number.isFinite(state.specs?.bodyHealth)) specs.push(["Body health", `${state.specs.bodyHealth}%`])
    $("specs").replaceChildren(...specs.map(([label, value]) =>
        el("div", { className: "line" }, el("span", { textContent: label }), el("b", { textContent: value }))))
    const basket = list(state.basket)
    const lines = basket.slice(0, SHOWN_IN_BASKET).map(b =>
        el("div", { className: "line" }, el("span", { textContent: b.slot }), el("b", { textContent: b.label })))
    if (basket.length > SHOWN_IN_BASKET) {
        lines.push(el("div", { className: "line" }, el("span", { textContent: `And ${basket.length - SHOWN_IN_BASKET} more` }), el("b")))
    }
    if (!basket.length) lines.push(el("div", { className: "line empty", textContent: "No pending modifications" }))
    else lines.push(el("div", { className: "line total" }, el("span", { textContent: "Basket" }), el("b", { textContent: state.totalText || "Free" })))
    $("basket").replaceChildren(...lines)
    $("cash").textContent = state.cashText || ""
}

function showKeys() {
    const kit = view === "part" && slot()?.kit
    const keys = view === "part"
        ? [["Browse", "A D", null], ...(slot()?.cat === "rims" ? [["Style", "Q E", null]] : slot() && filtered(slot()) ? [["Family", "Q E", null]] : []), ...(secondOf(slot()) ? [[secondOf(slot()).label, "↑ ↓", null]] : []), ...(kit ? [[menu.pay === "cash" ? "Buy kit" : "Install kit", "Enter", installKit]] : []), ["Back", "Esc", back]]
        : [["Revert all", "R", revert], [menu.pay === "cash" ? "Buy" : "Apply", "B", buy], ["Select", "Enter", open], [group ? "Back" : "Exit", "Esc", group ? back : close]]
    // The camera's keys, when the game gave the shop one (camera.lua).
    if (state.view) {
        const cam = [["Look", "Drag", null], [state.view === "inside" ? "Outside" : "Interior", "C", switchView]]
        if (state.view === "outside") cam.splice(1, 0, ["Zoom", "Scroll", null])
        keys.unshift(...cam)
    }
    document.body.classList.toggle("can-turn", !!state.view)
    const empty = !list(state.basket).length
    // Without an action it's a hint how to do something with the mouse or
    // keys, not a button: shown as plain text.
    $("keys").replaceChildren(...keys.map(([label, k, act]) => act
        ? el("button", { onclick: () => act(), disabled: (empty && (k === "B" || k === "R")) || (act === installKit && (state.busy || !empty)) }, el("span", { textContent: label }), key(k))
        : el("span", { className: "hint" }, el("span", { textContent: label }), key(k))))
}

function showStatus() {
    let text = state.said || "", bad = state.bad === true
    if (state.busy) text = "Fitting…"
    else if (!text && view === "part") {
        const s = slot()
        if (s?.kit) text = list(state.basket).length ? "Apply or revert pending modifications first." : s.engines?.[cursor - 1] ? `Includes ${s.engines[cursor - 1].toLowerCase()}. Installing replaces the current build.` : "Installing replaces the vehicle's current build."
        else if (s && misfit(s, cursor)) [text, bad] = ["Doesn't fit this car", true]
        else if (s && picked(s) === cursor && cursor > 1) text = "In your basket, on the car now"
        else if (s && cursor === 1) text = onCar(s, 1) ? "As it came" : "Puts back the rims it came with"
    }
    $("status").textContent = text
    $("status").classList.toggle("bad", bad)
}

let ready = false          // every slot's options are here
function show() {
    if (!ready) return
    $("front").hidden = view !== "front"
    $("part").hidden = view !== "part"
    showTabs()
    if (view === "front") showSlots()
    else showPart()
    showCard()
    showKeys()
    showStatus()
}

// Doing --------------------------------------------------------------------

function open() {
    const s = slot()
    if (!s) return
    if (s.folder && s.folder !== "rims") {
        group = s.folder
        row = 0
        show()
        return
    }
    // Rims open on the style that is on the car.
    openPart(s.folder ? s.options.find(r => picked(r) > 1) || s.options[0] : s)
}

function openPart(s) {
    activeSlot = s
    view = "part"
    filter = "All"
    cursor = picked(s)
    ask("focus", { slot: s.id })
    show()
}

// Another style of rims, from the same page.
function selectRim(style) {
    if (style.id === activeSlot?.id) return
    flushPick()
    activeSlot = style
    cursor = picked(style)
    show()
}

// The next of the page's second choice. Rim size goes smaller or larger than
// the one on the car, counted from standard when it is as it came.
function stepSize(by) {
    const size = secondOf(slot())
    if (!size || state.busy) return
    if (size.cat !== "rimsize") {
        const all = available(size)
        const at = all.indexOf(picked(size)) - by
        return ask("pick", { slot: size.id, option: all[(at + all.length) % all.length] })
    }
    const indices = available(size).filter(i => i > 1)
    const now = picked(size) > 1 ? picked(size) : size.options.indexOf("Standard") + 1
    const next = by > 0 ? indices.find(i => i > now) : indices.findLast(i => i < now)
    if (next) ask("pick", { slot: size.id, option: next })
}

function back() {
    if (view === "front") {
        const from = group
        group = null
        row = Math.max(0, rows().findIndex(s => s.folder === from))
    } else {
        flushPick()
        ask("focus")
        activeSlot = null
    }
    view = "front"
    show()
}

function flushPick() {
    if (!settle) return
    clearTimeout(settle)
    settle = 0
    const s = slot()
    if (s && !misfit(s, cursor) && (state.busy || !onCar(s, cursor))) {
        ask("pick", { slot: s.id, option: cursor })
    }
}

// Shows option `i` and, once the player stops on it, puts it on the car.
function go(i) {
    const s = slot()
    if (!s) return
    cursor = Math.max(1, Math.min(s.options.length, i))
    showPart()
    showStatus()
    clearTimeout(settle)
    settle = s.kit ? 0 : setTimeout(flushPick, SETTLE_MS)
}

function stepOption(by) {
    const indices = optionIndices(slot())
    const index = Math.max(0, Math.min(indices.length - 1, indices.indexOf(cursor) + by))
    go(indices[index])
}

const buy = () => !state.busy && list(state.basket).length && ask("buy")
const installKit = () => !state.busy && !list(state.basket).length && slot()?.kit && ask("kit", { option: cursor })
const revert = () => list(state.basket).length && ask("revert")
const close = () => ask("close")
const switchView = () => state.view && ask("view")

$("prev").onclick = () => stepOption(-1)
$("next").onclick = () => stepOption(1)

function moveTab(by) {
    const n = menu.sections.length
    if (!n) return
    tab = (tab + by + n) % n
    row = 0
    group = null
    activeSlot = null
    view = "front"
    show()
}

function moveFilter(by) {
    if (!slot()) return
    if (slot().cat === "rims") {
        const styles = rimSlots()
        const at = styles.findIndex(s => s.id === slot().id)
        return selectRim(styles[(at + by + styles.length) % styles.length])
    }
    if (!filtered(slot())) return
    const names = families(slot())
    selectFilter(names[(names.indexOf(filter) + by + names.length) % names.length])
}

function moveRow(by) {
    const n = rows().length
    if (!n) return
    row = (row + by + n) % n
    showSlots()
}

// Esc closes as the key comes up, so the game never sees it go down.
let closing = false
addEventListener("keydown", event => {
    const k = event.key.toLowerCase()
    const front = view === "front"
    const acts = {
        q: () => front ? moveTab(-1) : moveFilter(-1), e: () => front ? moveTab(1) : moveFilter(1),
        w: () => front ? moveRow(-1) : stepSize(1), arrowup: () => front ? moveRow(-1) : stepSize(1),
        s: () => front ? moveRow(1) : stepSize(-1), arrowdown: () => front ? moveRow(1) : stepSize(-1),
        a: () => !front && stepOption(-1), arrowleft: () => !front && stepOption(-1),
        d: () => !front && stepOption(1), arrowright: () => !front && stepOption(1),
        enter: () => front ? open() : slot()?.kit ? installKit() : back(),
        backspace: () => !front && back(),
        b: () => front && buy(), r: () => front && revert(), c: switchView,
    }
    if (k === "escape") {
        event.preventDefault()
        if (!front || group) { if (!event.repeat) back() }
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

const told = {
    menu(data) {
        menu = { sections: list(data.sections), car: data.car ?? {}, pay: data.pay, colours: data.colours }
        tab = 0; row = 0; group = null; activeSlot = null; view = "front"
        ready = false
    },
    // The options of the menu's slots, in a few messages. Palettes end with
    // the menu's colours: { name, label, tab, swatch }.
    options(data) {
        const byId = new Map(menu.sections.flatMap(s => s.slots).map(s => [s.id, s]))
        for (const l of list(data.slots)) {
            const s = byId.get(l.id)
            if (!s) continue
            s.options = list(l.options)
            s.tabs = l.tabs && list(l.tabs)
            s.tabOf = l.tabOf && list(l.tabOf)
            s.swatches = { ...keyed(l.swatches) }
            if (l.palette) {
                s.tabs = s.tabs || []
                s.tabOf = s.tabOf || s.options.map(() => 0)
                for (const [, label, tabName, swatch] of list(menu.colours)) {
                    if (!s.tabs.includes(tabName)) s.tabs.push(tabName)
                    s.options.push(label)
                    s.tabOf.push(s.tabs.indexOf(tabName) + 1)
                    s.swatches[s.options.length] = swatch
                }
            }
        }
        if (data.last) ready = true
        show()
    },
    state(data) {
        state = data
        show()
    },
}

// Last: what Lua sent while the page loaded arrives at once.
ugc.onMessage(data => told[data.type]?.(data))
