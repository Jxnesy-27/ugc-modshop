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

function el(tag, props = {}, ...children) {
    const { selected, ...rest } = props
    const node = Object.assign(document.createElement(tag), rest)
    if (tag === "button" && !rest.type) node.type = "button"
    if (selected !== undefined) node.setAttribute("aria-selected", selected)
    node.append(...children)
    return node
}
const key = text => el("span", { className: "key", textContent: text })

const section = () => menu.sections[tab] ?? { slots: [] }
const slot = () => section().slots[row]
const picked = s => keyed(state.picks)[s.id] ?? 1
const misfit = (s, i) => list(keyed(state.misfits)[s.id]).includes(i)

// Showing ------------------------------------------------------------------

function showTabs() {
    const tabs = menu.sections.map((s, i) => el("button", {
        role: "tab", textContent: s.title, selected: i === tab,
        onclick: () => { tab = i; row = 0; view = "front"; show() },
    }))
    $("tabs").replaceChildren(key("Q"), ...tabs, key("E"))
}

function showSlots() {
    const rows = section().slots.map((s, i) => {
        const now = picked(s)
        const note = now > 1 ? s.options[now - 1] : `${s.options.length - 1} options`
        const small = el("small", { textContent: note, className: now > 1 ? "on" : "" })
        return el("button", {
            className: "row", role: "option", selected: i === row,
            onclick: () => { row = i; open() },
            onmouseenter: () => { row = i; showSlots() },
        }, el("span", { textContent: s.label }), small)
    })
    $("slots").replaceChildren(...rows)
    $("slots").children[row]?.scrollIntoView({ block: "nearest" })
}

function showPart() {
    const s = slot()
    if (!s) return
    const o = s.options[cursor - 1]
    $("crumb").textContent = `${section().title} /`
    $("part-name").textContent = s.label
    const fitted = picked(s) === cursor
    $("price-now").textContent = cursor === 1 ? "Fitted" : s.priceText
    $("option").textContent = o
    $("option").classList.toggle("misfit", misfit(s, cursor))
    $("index").textContent = `${cursor} / ${s.options.length}`
    $("price").title = fitted ? "On the car now" : ""
}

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
    if (!basket.length) lines.push(el("div", { className: "line empty", textContent: "Nothing in your basket yet." }))
    else lines.push(el("div", { className: "line total" }, el("span", { textContent: "Basket" }), el("b", { textContent: state.totalText || "Free" })))
    $("basket").replaceChildren(...lines)
    $("cash").textContent = state.cashText || ""
}

function showKeys() {
    const keys = view === "part"
        ? [["Browse", "A D", null], ["Back", "Esc", back]]
        : [["Revert all", "R", revert], [menu.pay === "cash" ? "Buy" : "Apply", "B", buy], ["Select", "Enter", open], ["Exit", "Esc", close]]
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
        ? el("button", { onclick: () => act(), disabled: empty && (k === "B" || k === "R") }, el("span", { textContent: label }), key(k))
        : el("span", { className: "hint" }, el("span", { textContent: label }), key(k))))
}

function showStatus() {
    let text = state.said || "", bad = state.bad === true
    if (state.busy) text = "Fitting…"
    else if (!text && view === "part") {
        const s = slot()
        if (s && misfit(s, cursor)) [text, bad] = ["Doesn't fit this car", true]
        else if (s && picked(s) === cursor && cursor > 1) text = "In your basket, on the car now"
        else if (s && cursor === 1) text = "As it came"
    }
    $("status").textContent = text
    $("status").classList.toggle("bad", bad)
}

function show() {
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
    view = "part"
    cursor = picked(s)
    show()
}

function back() {
    clearTimeout(settle)
    view = "front"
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
        if (picked(s) !== cursor && !misfit(s, cursor)) ask("pick", { slot: s.id, option: cursor })
    }, SETTLE_MS)
}

const buy = () => list(state.basket).length && ask("buy")
const revert = () => list(state.basket).length && ask("revert")
const close = () => ask("close")
const switchView = () => state.view && ask("view")

$("prev").onclick = () => go(cursor - 1)
$("next").onclick = () => go(cursor + 1)

function moveTab(by) {
    const n = menu.sections.length
    if (!n) return
    tab = (tab + by + n) % n
    row = 0
    view = "front"
    show()
}

function moveRow(by) {
    const n = section().slots.length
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
        q: () => moveTab(-1), e: () => moveTab(1),
        w: () => front && moveRow(-1), arrowup: () => front && moveRow(-1),
        s: () => front && moveRow(1), arrowdown: () => front && moveRow(1),
        a: () => !front && go(cursor - 1), arrowleft: () => !front && go(cursor - 1),
        d: () => !front && go(cursor + 1), arrowright: () => !front && go(cursor + 1),
        enter: () => front ? open() : back(),
        backspace: () => !front && back(),
        b: buy, r: () => front && revert(), c: switchView,
    }
    if (k === "escape") {
        event.preventDefault()
        if (!front) back()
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
        menu = { sections: list(data.sections), car: data.car ?? {}, pay: data.pay }
        tab = 0; row = 0; view = "front"
        show()
    },
    state(data) {
        state = data
        show()
    },
}

// Last: what Lua sent while the page loaded arrives at once.
ugc.onMessage(data => told[data.type]?.(data))
