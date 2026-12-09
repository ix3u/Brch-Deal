const RESOURCE = window.GetParentResourceName ? GetParentResourceName() : 'Brch-deal'

const SOUNDS = {
    pay: 'sound/pay.mp3',
    failed: 'sound/Failed.mp3',
}

const ICONS = {
    arrow:  '<svg viewBox="0 0 24 24"><path d="M5 12h14M13 6l6 6-6 6"/></svg>',
    back:   '<svg viewBox="0 0 24 24"><path d="M19 12H5M11 18l-6-6 6-6"/></svg>',
    check:  '<svg viewBox="0 0 24 24"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>',
    warn:   '<svg viewBox="0 0 24 24"><path d="M12 3.5L2.5 20h19L12 3.5zM12 10v4.5M12 17.5v.01"/></svg>',
    search: '<svg viewBox="0 0 24 24"><circle cx="11" cy="11" r="7"/><path d="M20 20l-3.5-3.5"/></svg>',
    shield: '<svg viewBox="0 0 24 24"><path d="M12 3l7 3v5c0 5-3.2 8.2-7 10-3.8-1.8-7-5-7-10V6l7-3z"/></svg>',
    box:    '<svg viewBox="0 0 24 24"><path d="M3 7.5L12 3l9 4.5v9L12 21l-9-4.5zM3 7.5L12 12l9-4.5M12 12v9"/></svg>',
    tag:    '<svg viewBox="0 0 24 24"><path d="M3 12V4h8l10 10-8 8z"/><circle cx="7.5" cy="8.5" r="1.3"/></svg>',
    done:   '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="9"/><path d="M8 12.5l3 3 5-6"/></svg>',
    eye:    '<svg viewBox="0 0 24 24"><path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/></svg>',
    pen:    '<svg viewBox="0 0 24 24"><path d="M4 20h4L19 9l-4-4L4 16zM13.5 6.5l4 4"/></svg>',
    wallet: '<svg viewBox="0 0 24 24"><path d="M4 7h14a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H5a1 1 0 0 1-1-1V7zM4 7l11-3v3M16 13.5h.01"/></svg>',
    card:   '<svg viewBox="0 0 24 24"><rect x="3" y="5" width="18" height="14" rx="2"/><path d="M3 10h18"/></svg>',
    x:      '<svg viewBox="0 0 24 24"><path d="M6 6l12 12M18 6L6 18"/></svg>',
}

const SELLER_STEPS = [
    ['box', 'Select an item', 'Pick what you sell'],
    ['tag', 'Set the terms', 'Price and quantity'],
    ['done', 'Confirm deal', 'Wait for the buyer'],
]

const BUYER_STEPS = [
    ['eye', 'Review the offer', 'Item and price'],
    ['card', 'Pick payment', 'Cash or bank'],
    ['done', 'Confirm purchase', 'Buy now to finish'],
]

const SIDES = {
    sell:     { steps: SELLER_STEPS, active: () => (state.sent ? 2 : state.step) },
    decision: { steps: SELLER_STEPS, active: () => 2 },
    offer:    { steps: BUYER_STEPS, active: () => (state.method ? 2 : 1) },
}

const QUICK_PRICES = [
    [1000, '+1K'],
    [10000, '+10K'],
    [100000, '+100K'],
    [0, 'Clear'],
]

const PAYMENT_OPTIONS = [
    ['cash', 'wallet', 'Cash', 'Pay from your pocket'],
    ['bank', 'card', 'Bank', 'Pay from your account'],
]

const SELLER_MOVES = [
    ['deliver', 'check', 'Deliver', 'Hand over the item and keep the money'],
    ['scam', 'warn', 'Scam', 'Keep the item and start a fight'],
]


const state = {
    mode: null,
    view: null,
    data: null,
    board: null,
    step: 0,
    sent: false,
    method: 'cash',
    choice: 'deliver',
    locked: false,
    busy: false,
    items: [],
    target: null,
    sel: null,
    fake: false,
    amount: '1',
    price: '',
    search: '',
    err: '',
    imagePath: '',
    maxPrice: 10000000,
}


const $ = (id) => document.getElementById(id)

const esc = (value) => String(value ?? '').replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`)

const money = (n) => '$' + Number(n || 0).toLocaleString('en-US')

const digits = (value) => (value ? Number(value).toLocaleString('en-US') : '')

const img = (name) => `<img src="${esc(state.imagePath + name)}" onerror="this.style.visibility='hidden'">`

const post = (name, data = {}) => fetch(`https://${RESOURCE}/${name}`, { method: 'POST', body: JSON.stringify(data) })
    .then((r) => r.json())
    .catch(() => null)

const replay = (el, cls) => {
    el.classList.remove(cls)
    void el.offsetWidth
    el.classList.add(cls)
}

const limit = () => (state.fake ? state.sel.max : Math.min(state.sel.owned, state.sel.max))

const calc = () => `Unit ${money(state.price)}  ×  ${parseInt(state.amount, 10) || 0}`

const total = () => money((parseInt(state.price, 10) || 0) * (parseInt(state.amount, 10) || 0))

const trustOf = (sold, scams) => {
    const deals = sold + scams
    return deals ? Math.round((sold / deals) * 100) : 100
}

const tierOf = (sold, scams) => {
    const trust = trustOf(sold, scams)
    if (trust < 40) return ['scammer', 'SCAMMER']
    if (trust < 70) return ['shady', 'SHADY']
    if (sold >= 50 && trust >= 90) return ['legend', 'LEGEND']
    if (trust >= 90) return ['trusted', 'TRUSTED']
    return ['dealer', 'DEALER']
}

const myProfile = () => state.board?.me || state.data?.profile || {}


const ui = {
    head: (title, desc) => `
        <div class="title">${title}</div>
        <div class="desc">${desc}</div>`,

    hero: (d, caption, chips) => `
        <div class="hero">
            <div class="spot">${img(d.image)}</div>
            <div class="hero-info">
                <small>${caption}</small>
                <div class="hero-name">${esc(d.label)}</div>
                <div class="chips">${chips.map((c) => `<span class="chip">${c}</span>`).join('')}</div>
            </div>
        </div>`,

    option: ([key, icon, name, sub], act, on, extra = '') => `
        <button class="opt ${extra} ${on ? 'on' : ''}" data-act="${act}" data-v="${key}">
            <span class="opt-icon">${ICONS[icon]}</span>
            <span class="opt-text"><b>${name}</b><small>${sub}</small></span>
            <span class="tick">${ICONS.check}</span>
        </button>`,

    sum: (caption, detail, amount, ids = false) => `
        <div class="sum">
            <div>
                <small>${caption}</small>
                <span ${ids ? 'id="calc"' : ''}>${detail}</span>
            </div>
            <b ${ids ? 'id="total"' : ''}>${amount}</b>
        </div>`,

    row: (r, i) => {
        const trust = trustOf(r.sold, r.scams)
        const [tier, label] = tierOf(r.sold, r.scams)
        return `
        <div class="row ${r.me ? 'me' : ''}">
            <span class="pos ${i < 3 ? 'p' + (i + 1) : ''}">${String(i + 1).padStart(2, '0')}</span>
            <span class="player">${esc(r.name)}${r.me ? '<span class="you">YOU</span>' : ''}</span>
            <span class="num ${r.sold ? '' : 'zero'}">${r.sold}</span>
            <span class="num ${r.scams ? 'bad' : 'zero'}">${r.scams}</span>
            <span class="trustbar ${trust < 70 ? 'low' : ''}"><i style="--w:${trust}%"></i>${trust}%</span>
            <span class="tier ${tier}">${label}</span>
        </div>`
    },

    tile: (it) => `
        <button class="tile" data-act="pick" data-name="${esc(it.name)}">
            ${img(it.image)}
            <b>${esc(it.label)}</b>
        </button>`,
}


const views = {
    board: () => {
        const rows = state.board.loading
            ? '<div class="empty">Loading</div>'
            : (state.board.rows || []).map(ui.row).join('') || '<div class="empty">No records yet</div>'
        return ui.head('Leaderboard', 'Top 35 names on the street') + `
        <div class="content board">
            <div class="row row-head">
                <span>#</span><span>Player</span><span>Sold</span><span>Scams</span><span>Trust</span><span>Rank</span>
            </div>
            <div class="rows">${rows}</div>
        </div>`
    },

    select: () => `
        <div class="top">
            <div class="title">Select an item</div>
            <label class="search">${ICONS.search}<input id="in-search" placeholder="Search" value="${esc(state.search)}"></label>
        </div>
        <div class="content">
            <div class="list" id="list"></div>
        </div>`,

    terms: () => {
        const { sel, fake } = state
        const hint = fake
            ? 'Take the money and keep the item, the buyer can hunt you down'
            : sel.owned ? 'The item is handed over once the buyer pays' : "You don't own this item, only a scam is possible"
        return ui.head('Set the price', 'Choose the deal type, price and quantity') + `
        <div class="content">
            <div class="hero">
                <div class="spot">${img(sel.image)}</div>
                <div class="hero-info">
                    <small>SELECTED ITEM</small>
                    <div class="hero-name">${esc(sel.label)}</div>
                    <div class="chips">
                        <span class="chip ${sel.owned ? 'ok' : 'no'}">${sel.owned ? 'In stock ' + sel.owned : 'Not in stock'}</span>
                        <span class="chip">Max ${limit()}</span>
                    </div>
                </div>
                <button class="swap" data-act="back">Change</button>
            </div>

            <div class="switch ${fake ? 'is-fake' : ''}">
                <i></i>
                <button class="${fake ? '' : 'on'}" data-act="real" ${sel.owned ? '' : 'disabled'}>${ICONS.shield}Real deal</button>
                <button class="${fake ? 'on' : ''}" data-act="fake">${ICONS.warn}Scam</button>
            </div>
            <div class="hint">${hint}</div>

            <div class="fields">
                <div>
                    <div class="label">Price per unit</div>
                    <div class="input">
                        <span class="currency">$</span>
                        <input id="in-price" placeholder="0" value="${esc(digits(state.price))}">
                    </div>
                    <div class="quick">${QUICK_PRICES.map(([v, l]) => `<button data-act="add" data-v="${v}">${l}</button>`).join('')}</div>
                </div>
                <div>
                    <div class="label">Quantity<span>MAX ${limit()}</span></div>
                    <div class="input stepper">
                        <button data-act="dec">&minus;</button>
                        <input id="in-amount" value="${esc(state.amount)}">
                        <button data-act="inc">+</button>
                    </div>
                </div>
            </div>

            ${ui.sum('TOTAL', calc(), total(), true)}
            <div class="error" id="err">${esc(state.err)}</div>

            <div class="actions">
                <button class="link" data-act="back">${ICONS.back}Back</button>
                <button class="btn" data-act="send">Send deal ${ICONS.arrow}</button>
            </div>
        </div>`
    },

    sent: () => `
        <div class="sent">
            <div class="spot">${img(state.sel.image)}</div>
            <div class="title">Deal sent</div>
            <div class="desc"><b>${esc(state.sel.label)}</b> for <b>${total()}</b> is waiting for the buyer</div>
            <div class="wait"><i></i><i></i><i></i></div>
        </div>
        <div class="actions">
            <button class="btn" data-act="close">Close</button>
        </div>`,

    offer: () => {
        const d = state.data
        const unit = Math.round(d.price / (d.amount || 1))
        const options = PAYMENT_OPTIONS.filter(([key]) => key !== 'bank' || d.bank !== false)
        return ui.head('Review the deal', `<b>${esc(d.sellerName || 'A player')}</b> is offering you an item`) + `
        <div class="content">
            ${ui.hero(d, 'ON OFFER', [`Qty ${esc(d.amount)}`, `Unit ${money(unit)}`])}
            <div class="label spaced">Payment method</div>
            <div class="opts">${options.map((o) => ui.option(o, 'method', state.method === o[0])).join('')}</div>
            ${ui.sum('TOTAL', `${esc(d.amount)} × ${money(unit)}`, money(d.price))}
            <div class="actions">
                <button class="link" data-act="decline">${ICONS.x}Decline</button>
                <button class="btn" data-act="buy" ${state.method ? '' : 'disabled'}>Buy now ${ICONS.arrow}</button>
            </div>
        </div>`
    },

    decision: () => {
        const d = state.data
        const buyer = esc(d.buyerName || 'The buyer')
        const scam = state.choice === 'scam'
        return ui.head('Complete the deal', `<b>${buyer}</b> paid, choose your final move`) + `
        <div class="content">
            ${ui.hero(d, 'BOUGHT BY ' + buyer, [`×${esc(d.amount)}`, `Paid by ${d.method === 'bank' ? 'bank' : 'cash'}`])}
            <div class="label spaced">Your move</div>
            <div class="opts">${SELLER_MOVES.map((m) => ui.option(m, 'move', state.choice === m[0], m[0] === 'scam' ? 'bad' : '')).join('')}</div>
            ${ui.sum(scam ? 'YOU KEEP' : 'YOU RECEIVE', scam ? 'The fight starts right away' : 'Paid on delivery', money(d.price))}
            <div class="actions">
                <button class="btn ${scam ? 'danger' : ''}" data-act="confirm-move">${scam ? 'Confirm scam' : 'Deliver item'} ${ICONS.arrow}</button>
            </div>
        </div>`
    },
}


function renderProfile() {
    const p = myProfile()
    const sold = p.sold || 0
    const bought = p.bought || 0
    const scams = p.scams || 0
    const deals = sold + scams
    const trust = trustOf(sold, scams)
    const veil = state.mode === 'offer' && !p.me
    const scammer = !veil && scams > 0 && trust < 60

    const role = p.me ? 'YOU' : veil ? 'SELLER' : 'DEALER'
    const badge = scammer
        ? '<span class="flag">SCAMMER</span>'
        : p.rank ? `<span class="top-rank">TOP <b>${p.rank}</b></span>` : ''

    const name = p.me
        ? `<label class="name edit">
               <span class="fit">
                   <span id="alias-fit">${esc(p.alias || p.name)}</span>
                   <input id="in-alias" size="1" maxlength="16" spellcheck="false" placeholder="${esc(p.name)}" value="${esc(p.alias || '')}">
               </span>
               ${ICONS.pen}
           </label>`
        : `<div class="name">${esc(p.name || (state.target ? `Player #${state.target}` : 'Unknown'))}</div>`

    const meter = Array.from({ length: 10 }, (_, i) => `<i class="${i < Math.round(trust / 10) ? 'on' : ''}"></i>`).join('')

    const footer = veil
        ? '<div class="veil">No one knows how this ends, trust your gut</div>'
        : `<div class="trust"><span>TRUST</span><b>${deals ? trust + '%' : 'NEW'}</b></div>
           <div class="meter ${trust < 60 ? 'low' : ''}">${meter}</div>`

    $('who').innerHTML = `
        <div class="who-top"><small>${role}</small>${badge}</div>
        ${name}
        <div class="stats">
            <span><b>${sold}</b> sold</span>
            <span><b>${bought}</b> bought</span>
            ${veil ? '' : `<span class="${scams ? 'bad' : ''}"><b>${scams}</b> scams</span>`}
        </div>
        ${footer}`
}

function renderSide() {
    const side = SIDES[state.mode]
    const active = side.active()
    const steps = $('steps')

    steps.classList.toggle('off', !!state.board)
    steps.innerHTML = side.steps.map(([icon, name, hint], i) => `
        <li class="${i < active ? 'done' : i === active ? 'active' : ''}">
            ${ICONS[icon]}
            <div><b>${name}</b><small>${hint}</small></div>
            <span class="n">0${i + 1}</span>
        </li>`).join('')

    $('btn-board').classList.toggle('on', !!state.board)
    $('close-label').textContent = state.mode === 'offer' ? 'Decline' : 'Close'
    renderProfile()
}

function renderList() {
    const q = state.search.trim().toLowerCase()
    const items = state.items.filter((it) => !q || it.label.toLowerCase().includes(q) || it.name.toLowerCase().includes(q))
    $('list').innerHTML = items.map(ui.tile).join('') || '<div class="empty">No items found</div>'
}

function currentView() {
    if (state.board) return 'board'
    if (state.mode !== 'sell') return state.mode
    if (state.sent) return 'sent'
    return state.step ? 'terms' : 'select'
}

function render() {
    renderSide()

    const main = $('main')
    const view = currentView()
    main.innerHTML = views[view]()

    if (view !== state.view) {
        state.view = view
        replay(main, 'anim')
    }

    if (view === 'select') renderList()

    const focus = $('in-search') || $('in-price')
    if (focus) setTimeout(() => focus.focus(), 30)
}


function open(mode, data, msg) {
    Object.assign(state, {
        mode,
        data,
        view: null,
        board: null,
        step: 0,
        sent: false,
        method: mode === 'offer' ? null : 'cash',
        choice: 'deliver',
        locked: false,
        busy: false,
        err: '',
        imagePath: msg.imagePath || '',
        maxPrice: msg.maxPrice || state.maxPrice,
    })

    if (mode === 'sell') {
        Object.assign(state, { items: data.items || [], target: data.target, sel: null, amount: '1', price: '', search: '' })
    }

    render()
    fit()
    $('device').classList.add('show')
}

function hide() {
    $('device').classList.remove('show')
    state.mode = null
}

function finish(name, payload) {
    if (state.locked) return
    state.locked = true
    hide()
    post(name, payload)
}

function fit() {
    const scale = Math.min(1, innerHeight / 760, innerWidth / 1110)
    document.documentElement.style.setProperty('--fit', scale.toFixed(3))
}


function setError(msg) {
    state.err = msg
    const el = $('err')
    if (el) el.textContent = msg
}

function validate() {
    const max = limit()
    const amount = parseInt(state.amount, 10)
    const price = parseInt(state.price, 10)
    if (!(price >= 1)) return 'Enter a price'
    if (!(amount >= 1 && amount <= max)) return `Quantity must be between 1 and ${max}`
    if (price * amount > state.maxPrice) return `Max total is ${money(state.maxPrice)}`
    return ''
}

async function sendDeal() {
    if (state.busy) return
    const err = validate()
    if (err) return setError(err)

    setError('')
    state.busy = true
    const res = await post('sendDeal', { item: state.sel.name, amount: Number(state.amount), price: Number(state.price), fake: state.fake })
    state.busy = false

    if (!state.mode) return
    if (res?.ok) {
        state.sent = true
        return render()
    }
    setError(res?.error || 'Could not send the deal')
}

function setFake(fake) {
    if (state.fake === fake) return
    state.fake = fake
    state.amount = String(Math.min(Number(state.amount) || 1, limit()))
    render()

    const sw = document.querySelector('.switch')
    sw.classList.toggle('is-fake', !fake)
    void sw.offsetWidth
    sw.classList.toggle('is-fake', fake)
}

function syncTotal() {
    $('total').textContent = total()
    $('calc').textContent = calc()
}

function syncTerms() {
    $('in-price').value = digits(state.price)
    $('in-amount').value = state.amount
    syncTotal()
    if (state.err) setError('')
}


async function toggleBoard() {
    if (state.board) {
        state.board = null
        return render()
    }
    state.board = { loading: true }
    render()

    const data = await post('leaderboard')
    if (!state.board || !state.mode) return
    state.board = { rows: data?.rows || [], me: data?.me }
    render()
}

function commitAlias(input) {
    const me = state.board?.me || (state.data?.profile?.me && state.data.profile)
    if (!me) return

    const alias = input.value.trim().slice(0, 16)
    const next = alias.length >= 3 ? alias : null
    const prev = me.alias || null
    if (next === prev) return input.blur()

    applyAlias(me, next)
    post('setAlias', { alias: next || '' }).then((res) => {
        if (res?.ok) return
        applyAlias(me, prev)
        document.querySelector('.name.edit')?.classList.add('bad')
    })
}

function applyAlias(me, alias) {
    me.alias = alias
    if (state.data?.profile?.me) state.data.profile.alias = alias
    state.board?.rows?.forEach((r) => r.me && (r.name = alias || me.name))
    render()
}


const actions = {
    close: () => finish('close'),

    pick: (el) => {
        state.sel = state.items.find((it) => it.name === el.dataset.name)
        if (!state.sel) return
        Object.assign(state, { step: 1, amount: '1', err: '', fake: !state.sel.owned })
        render()
    },

    back: () => {
        Object.assign(state, { step: 0, err: '' })
        render()
    },

    real: () => setFake(false),
    fake: () => setFake(true),
    send: sendDeal,

    add: (el) => {
        const value = Number(el.dataset.v)
        state.price = value ? String(Math.min((Number(state.price) || 0) + value, state.maxPrice)) : ''
        syncTerms()
    },

    inc: () => {
        state.amount = String(Math.min((Number(state.amount) || 0) + 1, limit()))
        syncTerms()
    },

    dec: () => {
        state.amount = String(Math.max((Number(state.amount) || 1) - 1, 1))
        syncTerms()
    },

    method: (el) => {
        state.method = el.dataset.v
        document.querySelectorAll('[data-act=method]').forEach((b) => b.classList.toggle('on', b === el))
        document.querySelector('[data-act=buy]').disabled = false
        renderSide()
    },

    buy: () => state.method && finish('respond', { id: state.data.id, method: state.method }),
    decline: () => finish('respond', { id: state.data.id, method: 'decline' }),

    move: (el) => {
        state.choice = el.dataset.v
        render()
    },

    'confirm-move': () => finish('decision', { id: state.data.id, choice: state.choice }),
}

function onEscape() {
    if (!state.mode) return
    if (state.board) return toggleBoard()
    if (state.mode === 'offer') return actions.decline()
    actions.close()
}


let payTimer

function showPaid(d) {
    $('pay-title').textContent = d.role === 'seller' ? 'Payment received' : 'Payment sent'
    $('pay-amount').textContent = money(d.price)
    $('pay-method').textContent = d.method === 'bank' ? 'Bank' : 'Cash'
    $('pay-time').textContent = new Date().toLocaleTimeString('en-GB', { hour: '2-digit', minute: '2-digit' })
    replay($('pay'), 'show')

    clearTimeout(payTimer)
    payTimer = setTimeout(() => $('pay').classList.remove('show'), 3200)
}

let audio

function playSound({ name, volume, pan }) {
    if (!SOUNDS[name]) return
    audio = audio || new AudioContext()

    const el = new Audio(SOUNDS[name])
    const gain = audio.createGain()
    const panner = audio.createStereoPanner()
    gain.gain.value = Math.max(0, Math.min(volume ?? 0.45, 1))
    panner.pan.value = Math.max(-1, Math.min(pan || 0, 1))

    audio.createMediaElementSource(el).connect(gain).connect(panner).connect(audio.destination)
    audio.resume()
    el.play().catch(() => {})
}

let fightTick, fightHide

function showFight(d) {
    const word = $('fight-word')
    const say = (text, sub) => {
        word.textContent = text
        $('fight-sub').textContent = sub
        replay(word, 'pop')
    }

    clearInterval(fightTick)
    clearTimeout(fightHide)

    let left = d.countdown || 5
    say(left, 'GET READY')
    replay($('fight'), 'show')

    fightTick = setInterval(() => {
        if (--left > 0) return say(left, 'GET READY')
        clearInterval(fightTick)
        say('FIGHT!', 'NO MERCY')
        fightHide = setTimeout(() => $('fight').classList.remove('show'), d.time || 3200)
    }, 1000)
}


$('main').addEventListener('click', (e) => {
    const el = e.target.closest('[data-act]')
    if (el) actions[el.dataset.act](el)
})

$('main').addEventListener('input', ({ target }) => {
    if (target.id === 'in-search') {
        state.search = target.value
        return renderList()
    }

    const value = target.value.replace(/\D/g, '').slice(0, 9)
    if (target.id === 'in-price') {
        state.price = value
        target.value = digits(value)
    }
    if (target.id === 'in-amount') {
        state.amount = value
        target.value = value
    }
    syncTotal()
    if (state.err) setError('')
})

$('app').addEventListener('keydown', (e) => {
    if (e.target.id === 'in-alias') {
        e.stopPropagation()
        if (e.key === 'Enter') commitAlias(e.target)
        if (e.key === 'Escape') {
            e.target.value = myProfile().alias || ''
            e.target.blur()
        }
        return
    }
    if (e.key === 'Enter' && state.mode === 'sell' && state.step === 1 && !state.sent) sendDeal()
})

$('app').addEventListener('input', (e) => {
    if (e.target.id !== 'in-alias') return
    const value = e.target.value.replace(/[^A-Za-z0-9 _\-]/g, '')
    if (value !== e.target.value) e.target.value = value
    $('alias-fit').textContent = value || e.target.placeholder
})

$('app').addEventListener('focusout', (e) => {
    if (e.target.id === 'in-alias') commitAlias(e.target)
})

$('steps').addEventListener('click', () => state.board && toggleBoard())
$('btn-board').addEventListener('click', toggleBoard)
$('btn-close').addEventListener('click', onEscape)

document.addEventListener('keydown', (e) => e.key === 'Escape' && onEscape())
addEventListener('resize', fit)

addEventListener('message', ({ data: msg = {} }) => {
    switch (msg.action) {
        case 'sell':
        case 'offer':
        case 'decision': return open(msg.action, msg.data || {}, msg)
        case 'fight':    return showFight(msg.data || {})
        case 'paid':     return showPaid(msg.data || {})
        case 'sound':    return playSound(msg)
        case 'close':    return hide()
    }
})

fit()
