// FD Fishing screens: cast meter, fight, handheld sonar and traders. No framework.
const isGame = typeof GetParentResourceName === 'function';
const resource = isGame ? GetParentResourceName() : 'FD_Fishing';

const byId = (id) => document.getElementById(id);
const escapeHtml = (value) => String(value ?? '').replace(/[&<>"']/g, (character) => `&#${character.charCodeAt(0)};`);
// Lua sends empty tables as {} instead of [], so treat anything that isn't an array as empty
const list = (value) => (Array.isArray(value) ? value : []);
const money = (value) => '$' + Number(value || 0).toLocaleString('en-US');
const kilos = (grams) => (grams >= 100000 ? Math.round(grams / 1000) : (grams / 1000).toFixed(2)) + ' kg';
const image = (item) => `<span class="tile"><img src="../images/${encodeURIComponent(item)}.png" alt=""></span>`;

const ZONES = { fresh: 'Fresh water', coast: 'Coastal waters', deep: 'Deep sea' };
const RARITIES = { common: 'Common', uncommon: 'Uncommon', rare: 'Rare', epic: 'Epic', legendary: 'Legendary' };
const TROPHY_FRACTION = 0.8;

function post(name, data = {}) {
    if (!isGame) { console.log('post', name, JSON.stringify(data)); return; }
    fetch(`https://${resource}/${name}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data) }).catch(() => {});
}

// ---------- sonar picture, shared by the fight and the water page ----------

// time scrolls to the left. depth and fish strength decide what the echo looks like
function drawSonar(canvas, time, targets) {
    const context = canvas.getContext('2d');
    const { width, height } = canvas;
    const water = context.createLinearGradient(0, 0, 0, height);
    water.addColorStop(0, '#2f6d80');
    water.addColorStop(1, '#0f2530');
    context.fillStyle = water;
    context.fillRect(0, 0, width, height);

    // the sea bed in three layers, the far ones slower
    [[0.70, '#1d4c5b', 18], [0.79, '#163c49', 32], [0.90, '#0f2530', 50]].forEach(([level, colour, speed]) => {
        context.fillStyle = colour;
        context.beginPath();
        context.moveTo(0, height);
        for (let x = 0; x <= width; x += 8) {
            const along = x + time * speed + level * 900;
            context.lineTo(x, height * level + Math.sin(along * 0.009) * height * 0.05 + Math.sin(along * 0.023) * height * 0.02);
        }
        context.lineTo(width, height);
        context.fill();
    });

    // fish show up as arches, like on a real fishfinder
    context.lineCap = 'round';
    targets.forEach(({ x, depth, size }) => {
        const y = 14 + depth * height * 0.62 + size * 0.4;
        [['rgba(255, 198, 92, 0.16)', 0.62], ['rgba(255, 198, 92, 0.35)', 0.38], ['#ffd993', 0.16]].forEach(([colour, thickness]) => {
            context.strokeStyle = colour;
            context.lineWidth = size * thickness;
            context.beginPath();
            context.ellipse(x, y, size, size * 0.62, 0, Math.PI * 1.12, Math.PI * 1.88);
            context.stroke();
        });
    });
}

// ---------- casting and fight ----------

let hudMode = null;   // 'ready' | 'charge' | 'waiting' | 'bite' | 'fight'
let fight = null;
let hudFrame = 0;     // running requestAnimationFrame, 0 when nothing is animating
let chargeStart = 0;
let charge = {};

function setHud(mode, hint, keys = '') {
    hudMode = mode;
    byId('hud').classList.toggle('hidden', !mode);
    byId('hud').classList.toggle('strike', mode === 'bite');
    byId('meter').classList.toggle('hidden', mode !== 'charge');
    byId('fight').classList.toggle('hidden', mode !== 'fight');
    byId('hint').textContent = hint || '';
    byId('keys').innerHTML = keys; // callers escape anything that is not fixed text
    cancelAnimationFrame(hudFrame);
    hudFrame = 0;
}

function animateCharge(now) {
    if (hudMode !== 'charge') return;
    const cycle = ((now - chargeStart) / charge.duration) % 2; // same formula as chargePower in client/main.lua
    const power = cycle <= 1 ? cycle : 2 - cycle;
    byId('meter-fill').style.width = `${power * 100}%`;
    byId('meter-value').textContent = `${Math.round(6 + (charge.maxCast - 6) * power)} m`;
    hudFrame = requestAnimationFrame(animateCharge);
}

function startFight(options) {
    setHud('fight', 'Hold to reel, let go when it runs', '<kbd>Space</kbd> or <kbd>Left mouse</kbd> to reel &nbsp; <kbd>Q</kbd> to cut the line');
    fight = new Fight(options);
    const echo = byId('echo');
    let previous = performance.now(), sentAt = 0;
    const animate = (now) => {
        if (hudMode !== 'fight') return;
        const seconds = Math.min(0.1, (now - previous) / 1000); // a frame hitch must not snap the line
        previous = now;
        const result = fight.update(seconds);
        const lineLeft = Math.min(1, fight.line / options.distance);
        const shake = fight.running ? Math.sin(now / 45) * 7 : 0;
        drawSonar(echo, now / 1000 * (fight.reeling ? 2 : 1), [{ x: 300 + lineLeft * 480 + shake, depth: 0.12 + lineLeft * 0.72, size: 34 + Math.min(40, options.strength * 17) }]);
        byId('tension-marker').style.left = `${Math.min(100, fight.tension)}%`;
        byId('fight').classList.toggle('danger', fight.tension >= 84);
        byId('fight-line').textContent = `${Math.max(0, fight.line).toFixed(1)} m`;
        byId('hint').textContent = fight.running ? 'It is running, give it line' : fight.slack > 0.6 ? 'The line is slack, reel in' : 'It is tiring, reel in';
        if (now - sentAt > 200) { sentAt = now; post('fightProgress', { lineLeft }); }
        if (result) {
            fight = null;
            post('fightEnd', { result });
            return setHud(null);
        }
        hudFrame = requestAnimationFrame(animate);
    };
    hudFrame = requestAnimationFrame(animate);
}

let catchTimer;
function showCatch(caught) {
    const card = byId('catch-card');
    const notices = [], warnings = [];
    card.dataset.rarity = caught.rarityKey || 'common';
    if (caught.record) notices.push('New server record');
    if (caught.trophy) notices.push('Trophy size');
    if (caught.illegal) warnings.push('Protected species. Keep it out of sight');
    if (!caught.stored) warnings.push('No room, so it went back in the water');
    card.innerHTML = `${image(caught.item)}<strong>${escapeHtml(caught.label)}</strong>
        ${caught.weight ? `<p class="figure">${kilos(caught.weight)}</p>` : ''}
        <p>${caught.rarity ? `<span class="rarity">${escapeHtml(caught.rarity)}</span>, ` : ''}${caught.experience} XP</p>
        ${notices.map((notice) => `<p class="notice">${notice}</p>`).join('')}${warnings.map((warning) => `<p class="notice warning">${warning}</p>`).join('')}`;
    card.classList.add('hidden');
    void card.offsetWidth; // restarts the animation when two catches follow each other
    card.classList.remove('hidden');
    clearTimeout(catchTimer);
    catchTimer = setTimeout(() => card.classList.add('hidden'), 5500);
}

// ---------- device ----------

let sonar = null;
let trader = null;
let grill = null;       // open while cooking
let cookingFrame = 0;
let page = '';
let baitAmount = 5;
let sweepFrame = 0;
let hotspotEndsAt = 0;

const SONAR_PAGES = { water: 'Water', log: 'Log', market: 'Market', tournament: 'Tournament', records: 'Records' };
const GRILL_PAGES = { cook: 'Cook' };
const traderPages = () => ({
    ...(trader.buysFish && { sell: 'Sell' }),
    ...(list(trader.stock).length && { supplies: 'Buy' }),
    ...(trader.contracts && { contracts: 'Contracts' }),
    ...(trader.upgrades && { upgrades: 'Upgrades' }),
    ...((list(trader.boats).length || trader.rented) && trader.boats && { boats: 'Boats' }),
});

function closeDevice() {
    byId('device').classList.add('hidden');
    cancelAnimationFrame(sweepFrame);
    cancelAnimationFrame(cookingFrame);
    sonar = trader = grill = null;
    post('close');
}

function levelBlock(profile) {
    const span = profile.nextXp ? (profile.xp - profile.levelXp) / (profile.nextXp - profile.levelXp) : 1;
    return `<div class="level"><div class="level-bar"><i style="width:${span * 100}%"></i></div>
        <p>${profile.nextXp ? `${(profile.nextXp - profile.xp).toLocaleString('en-US')} XP to level ${profile.level + 1}` : 'Highest level reached'}</p></div>`;
}

const minutesText = (seconds) => (seconds >= 60 ? `${Math.ceil(seconds / 60)} min` : `${Math.round(seconds)} s`);
const percentText = (factor, more, less) => { const change = Math.round((factor - 1) * 100); return change > 0 ? `${change}% ${more}` : change < 0 ? `${-change}% ${less}` : ''; };

function conditionsText({ speed, luck, storm }) {
    const effects = [percentText(speed, 'faster bites', 'slower bites'), percentText(luck, 'better odds of rare fish', 'worse odds of rare fish')].filter(Boolean);
    return `${effects.length ? effects.join(' and ') : 'Fish bite as usual'}.${storm ? ' Storm fish are out.' : ''}`;
}

const prizeText = (prizes) => list(prizes).map(money).join(', ');

const VIEWS = {
    water() {
        const { hotspot, bait, conditions, food } = sonar;
        const demand = list(sonar.species).find((species) => species.demand);
        return `<div class="sweep"><canvas id="sweep" width="1100" height="430"></canvas>
                ${hotspot ? `<div class="sweep-label"><span class="figure">${escapeHtml(hotspot.label)}</span>Fish are feeding here for <b id="hotspot-time"></b></div>` : ''}</div>
            <div class="facts">
                <div><h2>Feeding hotspot</h2>
                    <p>${hotspot ? `${escapeHtml(hotspot.zone)}. Bites come faster and rare fish are more likely while the shoal stays.` : 'No shoal on the sonar right now.'}</p>
                    ${hotspot ? '<p><button class="button main" data-action="waypoint">Mark on map</button></p>' : ''}
                    ${conditions ? `<h2>${escapeHtml(conditions.weather)}, ${escapeHtml(conditions.time.toLowerCase())}</h2><p>${conditionsText(conditions)}</p>` : ''}</div>
                <div><h2>On the hook</h2>
                    <p>${bait ? `${escapeHtml(bait)}. Use another bait from your inventory to swap it.` : 'Your best legal bait is used. Use a bait from your inventory to choose one.'}</p>
                    ${demand ? `<h2>In demand</h2><p>Dock traders pay ${sonar.bestDock ? 'up to ' : ''}${money(demand.price)} for ${escapeHtml(demand.label)} right now.</p>` : ''}
                    ${food ? `<h2>Well fed</h2><p>${escapeHtml(food.label)} gives better fishing luck for ${minutesText(food.secondsLeft)}.</p>` : ''}</div>
            </div>`;
    },
    log() {
        const species = list(sonar.species).filter((entry) => !entry.illegal || entry.amount); // protected species join the log once caught
        return Object.entries(ZONES).map(([zone, label]) => {
            // a fish living in two waters is listed under its first one
            const here = species.filter((entry) => list(entry.zones)[0] === zone);
            const caught = here.filter((entry) => entry.amount > 0).length;
            return here.length ? `<h2>${label}, ${caught} of ${here.length} caught</h2><div class="species">${here.map((entry) => {
                const size = entry.best / entry.maxWeight;
                return entry.amount
                    ? `<article data-rarity="${entry.rarity}" class="${size >= TROPHY_FRACTION ? 'trophy' : ''}">${image(entry.item)}<h3>${escapeHtml(entry.label)}</h3><div class="bar"><i style="width:${Math.min(100, size * 100)}%"></i></div><p>Best ${kilos(entry.best)}, ${entry.amount} caught</p></article>`
                    : `<article data-rarity="${entry.rarity}" class="unseen">${image(entry.item)}<h3>Not caught yet</h3><p>${RARITIES[entry.rarity]}${entry.night ? ', bites at night' : ''}${entry.storm ? ', bites in thunderstorms' : ''}</p></article>`;
            }).join('')}</div>` : '';
        }).join('');
    },
    market() {
        const species = list(sonar.species).sort((first, second) => second.price - first.price);
        const table = (rows) => `<table class="rows"><tr><th></th><th>Fish</th><th class="number">Price</th><th class="number">Compared to normal</th></tr>${rows.map((entry) => {
                const change = Math.round((entry.price / entry.basePrice - 1) * 100);
                return `<tr><td class="icon">${image(entry.item)}</td><td>${escapeHtml(entry.label)}<small>${list(entry.zones).map((zone) => ZONES[zone]).join(', ')}</small></td>
                    <td class="number">${money(entry.price)}</td><td class="number ${change > 0 ? 'up' : change < 0 ? 'down' : ''}">${change > 0 ? `${change}% up` : change < 0 ? `${-change}% down` : 'Normal'}</td></tr>`;
            }).join('')}</table>`;
        const illegal = species.filter((entry) => entry.illegal);
        return `<h2>Dock prices per fish</h2><p class="empty" style="margin-top:4px">${sonar.bestDock ? `Prices at the ${escapeHtml(sonar.bestDock)}, who pays the most. ` : ''}Every fish sold lowers its price. Sell something else while it recovers.</p>${table(species.filter((entry) => !entry.illegal))}
            ${illegal.length && sonar.smuggler ? `<h2>Illegal fish</h2><p class="empty" style="margin-top:4px">Only the smuggler buys these, for black money. They only bite on blood chum.</p>${table(illegal)}` : ''}`;
    },
    tournament() {
        const { standings, secondsLeft, nextIn, prizes } = sonar.tournament;
        if (secondsLeft === undefined) {
            return `<h2>No tournament right now</h2><p class="empty">${nextIn === undefined ? 'Watch for the announcement.' : `The next one can start in ${minutesText(nextIn)}.`} The best catch wins, scored by how big it is for its species. Prizes: ${prizeText(prizes)}.</p>`;
        }
        const rows = list(standings);
        return `<h2>${minutesText(secondsLeft)} left</h2><p class="empty">Land the biggest fish for its species. Prizes: ${prizeText(prizes)}.</p>
            ${rows.length ? `<table class="rows"><tr><th>Place</th><th>Angler</th><th>Best catch</th><th class="number">Score</th></tr>
            ${rows.map((entry) => `<tr class="${entry.you ? 'you' : ''}"><td>${entry.place}</td><td>${escapeHtml(entry.name)}</td><td>${escapeHtml(entry.label)}, ${kilos(entry.weight)}</td><td class="number">${(entry.score * 100).toFixed(1)}%</td></tr>`).join('')}</table>` : '<p class="empty">Nobody has landed a fish yet. Any catch takes the lead.</p>'}`;
    },
    records() {
        const leaders = list(sonar.leaders), records = list(sonar.records);
        return `<h2>Top anglers</h2>${leaders.length ? `<table class="rows"><tr><th>Place</th><th>Angler</th><th class="number">Level</th><th class="number">Fish</th></tr>
            ${leaders.map((entry, index) => `<tr class="${entry.you ? 'you' : ''}"><td>${index + 1}</td><td>${escapeHtml(entry.name)}</td><td class="number">${entry.level}</td><td class="number">${entry.catches}</td></tr>`).join('')}</table>` : '<p class="empty">Nobody has landed a fish yet. The first one takes the top spot.</p>'}
            <h2>Heaviest fish</h2>${records.length ? `<table class="rows"><tr><th></th><th>Fish</th><th>Caught by</th><th class="number">Weight</th></tr>
            ${records.map((entry) => `<tr><td class="icon">${image(entry.item)}</td><td>${escapeHtml(entry.label)}</td><td>${escapeHtml(entry.name)}</td><td class="number">${kilos(entry.weight)}</td></tr>`).join('')}</table>` : '<p class="empty">No records yet.</p>'}`;
    },
    sell() {
        const buying = list(trader.buying);
        const total = buying.reduce((sum, entry) => sum + entry.total, 0);
        if (!buying.length) {
            return `<h2>Nothing to sell</h2><p class="empty">${trader.smuggler ? 'The smuggler buys protected species. They only bite on blood chum.' : 'Bring fish or junk you pulled out of the water and it shows up here.'}</p>`;
        }
        return `<div class="toolbar"><h2>Your catch</h2><button class="button main" data-action="sell">Sell everything for ${money(total)}</button></div>
            <table class="rows">${buying.map((entry) => `<tr><td class="icon">${image(entry.item)}</td>
                <td>${escapeHtml(entry.label)}<small>${entry.amount} carried${entry.demand ? ', in demand' : entry.price < entry.basePrice ? ', price is down' : ''}</small></td>
                <td class="number">${money(entry.price)} each</td><td class="act"><button class="button" data-action="sell" data-item="${escapeHtml(entry.item)}">Sell for ${money(entry.total)}</button></td></tr>`).join('')}</table>`;
    },
    supplies() {
        const stock = list(trader.stock);
        const describe = (entry) => entry.group === 'rod' ? `Casts ${entry.maxCast} m, ${entry.power}x strength`
            : entry.group === 'bait' ? `${entry.luck}x rare fish, ${entry.speed}x bite speed` : entry.about || 'Hotspots, prices, records and your catch log';
        const rows = (group) => stock.filter((entry) => entry.group === group).map((entry) => {
            const price = entry.price * (group === 'bait' ? baitAmount : 1);
            const locked = trader.level < entry.level;
            return `<tr><td class="icon">${image(entry.item)}</td><td>${escapeHtml(entry.label)}<small>${describe(entry)}</small></td><td class="act">
                <button class="button" data-action="buy" data-item="${escapeHtml(entry.item)}" data-group="${group}" ${locked || trader.cash < price ? 'disabled' : ''}>${locked ? `Needs level ${entry.level}` : `Buy for ${money(price)}`}</button></td></tr>`;
        }).join('');
        const section = (title, group, extra = '') => rows(group) ? `<div class="toolbar"><h2>${title}</h2>${extra}</div><table class="rows">${rows(group)}</table>` : '';
        const quantity = `<div class="quantity" role="group" aria-label="Bait amount">${[1, 5, 10, 25].map((amount) => `<button data-action="quantity" data-amount="${amount}" aria-pressed="${amount === baitAmount}">${amount}</button>`).join('')}</div>`;
        return `${section('Bait', 'bait', quantity)}${section('Rods', 'rod')}${section('Gear', 'gear')}${section('Sonar', 'sonar')}`;
    },
    contracts() {
        return `<h2>Today's contracts</h2><p class="empty">The same orders for everyone, new ones every day.</p><table class="rows">${list(trader.contracts).map((contract) => `<tr>
            <td class="icon">${image(contract.item)}</td><td>${contract.amount} ${escapeHtml(contract.label)}<small>${contract.done ? 'Finished today' : `${contract.carried} of ${contract.amount} carried, ${contract.experience} XP`}</small></td>
            <td class="act"><button class="button" data-action="deliver" data-slot="${contract.slot}" ${contract.done || contract.carried < contract.amount ? 'disabled' : ''}>${contract.done ? 'Finished' : `Deliver for ${money(contract.reward)}`}</button></td></tr>`).join('')}</table>`;
    },
    upgrades() {
        const effect = { reel: 'faster reeling', line: 'stronger line' };
        return `<h2>Tackle upgrades</h2><p class="empty">These stay with you and work with every rod.</p><table class="rows">${list(trader.upgrades).map((upgrade) => {
            const locked = upgrade.price && trader.level < upgrade.level;
            const now = upgrade.owned ? percentText(upgrade.bonus, effect[upgrade.kind], '') : 'Standard';
            return `<tr><td>${escapeHtml(upgrade.label)}, step ${upgrade.owned} of ${upgrade.steps}<small>${now}${upgrade.price ? `, next ${percentText(upgrade.nextBonus, effect[upgrade.kind], '')}` : ''}</small></td>
                <td class="act">${upgrade.price ? `<button class="button" data-action="upgrade" data-kind="${upgrade.kind}" ${locked || trader.cash < upgrade.price ? 'disabled' : ''}>${locked ? `Needs level ${upgrade.level}` : `Upgrade for ${money(upgrade.price)}`}</button>` : 'Fully upgraded'}</td></tr>`;
        }).join('')}</table>`;
    },
    cook() {
        const fish = list(grill.fish);
        if (!fish.length) return '<h2>Nothing to cook</h2><p class="empty">Catch some fish and bring them to the grill. Protected species cannot be cooked.</p>';
        return `<h2>Your catch</h2><p class="empty">Every meal fills hunger and gives better fishing luck for a while.</p><table class="rows">${fish.map((entry) => {
            const meal = grill.meals[entry.meal], batch = Math.min(entry.amount, grill.maxPerBatch);
            const button = (amount) => `<button class="button" data-action="cook" data-item="${escapeHtml(entry.item)}" data-amount="${amount}" ${grill.cooking ? 'disabled' : ''}>Cook ${amount}</button>`;
            return `<tr><td class="icon">${image(entry.item)}</td><td>${entry.amount} ${escapeHtml(entry.label)}<small>${escapeHtml(meal.label)}: ${percentText(meal.luck, 'more luck', 'less luck')} for ${meal.minutes} min</small></td>
                <td class="act">${grill.cooking === entry.item ? '<div class="level-bar cooking"><i id="cooking-bar"></i></div>' : `${button(1)}${batch > 1 ? ` ${button(batch)}` : ''}`}</td></tr>`;
        }).join('')}</table>`;
    },
    boats() {
        if (trader.rented) {
            return `<h2>Your boat is out</h2><p class="empty">Bring it back to this dock to get your ${money(trader.rented)} deposit.</p><p style="margin-top:16px"><button class="button main" data-action="boardBoat">Get in the boat</button> <button class="button" data-action="returnBoat">Return boat</button></p>`;
        }
        return `<h2>Rent a boat</h2><p class="empty" style="margin-top:4px">The deposit comes back when you return the boat to a dock.</p><table class="rows">
            ${list(trader.boats).map((boat) => {
                const price = boat.price + boat.deposit, locked = trader.level < boat.level;
                return `<tr><td>${escapeHtml(boat.label)}<small>${money(boat.price)} rent, ${money(boat.deposit)} deposit</small></td><td class="act">
                    <button class="button" data-action="rentBoat" data-boat="${escapeHtml(boat.model)}" ${locked || trader.cash < price ? 'disabled' : ''}>${locked ? `Needs level ${boat.level}` : `Rent for ${money(price)}`}</button></td></tr>`;
            }).join('')}</table>`;
    },
};

function animateSweep() {
    cancelAnimationFrame(sweepFrame);
    const canvas = byId('sweep');
    if (!canvas) return;
    const shoal = sonar.hotspot ? [[600, .62, 30], [700, .42, 42], [790, .74, 26], [880, .54, 36], [985, .66, 30]] : [[860, .6, 24]];
    const still = matchMedia('(prefers-reduced-motion: reduce)').matches;
    const frame = (now) => {
        if (!canvas.isConnected) return;
        drawSonar(canvas, still ? 0 : now / 2500, shoal.map(([x, depth, size], index) => ({ x: x + (still ? 0 : Math.sin(now / 1700 + index) * 10), depth, size })));
        const left = Math.max(0, Math.round((hotspotEndsAt - Date.now()) / 1000));
        if (byId('hotspot-time')) byId('hotspot-time').textContent = left >= 60 ? `${Math.ceil(left / 60)} min` : `${left} s`;
        sweepFrame = requestAnimationFrame(frame);
    };
    sweepFrame = requestAnimationFrame(frame);
}

function renderDevice() {
    const pages = sonar ? SONAR_PAGES : grill ? GRILL_PAGES : traderPages();
    if (!pages[page]) page = Object.keys(pages)[0];
    byId('head').innerHTML = sonar
        ? `<div><h1>${escapeHtml(sonar.profile.name)}</h1><p>Level ${sonar.profile.level}, ${sonar.profile.catches} fish landed</p></div>${levelBlock(sonar.profile)}`
        : grill ? '<h1>Camp grill</h1><p>Turn your catch into meals</p>'
        : `<div><h1>${escapeHtml(trader.label)}</h1><p>Fishing level ${trader.level}</p></div><div class="level"><p>Your cash</p><p class="cash">${money(trader.cash)}</p></div>`;
    byId('softkeys').innerHTML = Object.entries(pages).map(([key, label]) => `<button data-page="${key}" ${key === page ? 'aria-current="page"' : ''}>${label}</button>`).join('')
        + '<button class="close" data-action="close">Close</button>';
    byId('view').innerHTML = VIEWS[page]();
    byId('device').classList.remove('hidden');
    animateSweep();
}

byId('device').addEventListener('click', (event) => {
    const button = event.target.closest('button');
    if (!button || button.disabled) return;
    const { action, item, group, boat, amount, kind, slot } = button.dataset;
    if (button.dataset.page) { page = button.dataset.page; byId('view').scrollTop = 0; return renderDevice(); }
    if (action === 'close') return closeDevice();
    if (action === 'quantity') { baitAmount = Number(amount); return renderDevice(); }
    if (action === 'waypoint') return post('waypoint', { x: sonar.hotspot.x, y: sonar.hotspot.y });
    if (action === 'buy') return post('buy', { trader: trader.id, item, amount: group === 'bait' ? baitAmount : 1 });
    if (action === 'sell') return post('sell', { trader: trader.id, item });
    if (action === 'rentBoat') return post('rentBoat', { trader: trader.id, boat });
    if (action === 'upgrade') return post('upgrade', { trader: trader.id, kind });
    if (action === 'deliver') return post('deliver', { trader: trader.id, slot: Number(slot) });
    if (action === 'cook') return post('cook', { item, amount: Number(amount) });
    if (action === 'boardBoat') { post('boardBoat', { trader: trader.id }); return closeDevice(); }
    if (action === 'returnBoat') return post('returnBoat', { trader: trader.id });
});

document.addEventListener('keydown', (event) => {
    if (event.key === 'Escape' && (sonar || trader || grill)) closeDevice();
});

// ---------- admin ----------

let admin = null; // { levels, steps, player } while the screen is open

const levelOf = (xp) => admin.levels.filter((needed) => xp >= needed).length;

function closeAdmin() {
    admin = null;
    byId('admin').classList.add('hidden');
    post('close');
}

function drawAdminSteps() {
    for (const kind of ['reel', 'line']) {
        byId(`admin-${kind}`).innerHTML = Array.from({ length: admin.steps[kind] + 1 }, (_, step) =>
            `<button type="button" data-kind="${kind}" data-step="${step}" aria-pressed="${step === admin.player[kind]}">${step || 'None'}</button>`).join('');
    }
}

// a changed ID hides the old player, so Save can never hit the wrong one
byId('admin-id').addEventListener('input', () => { admin.player = null; byId('admin-edit').classList.add('hidden'); });
byId('admin-find').addEventListener('submit', (event) => {
    event.preventDefault();
    post('adminLoad', { id: Number(byId('admin-id').value) });
});
// level and XP are the same value, so each fills in the other
byId('admin-level').addEventListener('input', ({ target }) => { if (target.validity.valid) byId('admin-xp').value = admin.levels[target.value - 1]; });
byId('admin-xp').addEventListener('input', ({ target }) => { if (target.validity.valid) byId('admin-level').value = levelOf(Number(target.value)); });
byId('admin-edit').addEventListener('click', ({ target }) => {
    if (!target.dataset.kind) return;
    admin.player[target.dataset.kind] = Number(target.dataset.step);
    drawAdminSteps();
});
byId('admin-edit').addEventListener('submit', (event) => {
    event.preventDefault();
    const { id, citizenid, reel, line } = admin.player;
    post('adminSave', { id, citizenid, reel, line, xp: Number(byId('admin-xp').value) });
});
byId('admin-tournament').addEventListener('click', () => post('adminTournament'));
byId('admin-hotspot').addEventListener('click', () => post('adminHotspot'));
byId('admin-close').addEventListener('click', closeAdmin);
document.addEventListener('keydown', (event) => { if (event.key === 'Escape' && admin) closeAdmin(); });

// ---------- messages from client/main.lua ----------

const HANDLERS = {
    ready() { setHud('ready', 'Hold to cast', '<kbd>Space</kbd> or <kbd>Left mouse</kbd> to cast &nbsp; <kbd>Q</kbd> to put the rod away'); },
    charge(data) { charge = data; chargeStart = performance.now(); setHud('charge', 'Let go to cast'); hudFrame = requestAnimationFrame(animateCharge); },
    waiting() { setHud('waiting', 'Waiting for a bite', '<kbd>Q</kbd> to put the rod away'); },
    castInfo(data) {
        if (hudMode !== 'waiting') return;
        byId('hint').textContent = data.hotspot ? 'Waiting for a bite in the feeding hotspot' : 'Waiting for a bite';
        byId('keys').innerHTML = `Water: ${escapeHtml(data.zone)}&emsp;Bait: ${escapeHtml(data.bait)}&emsp;<kbd>Q</kbd> to put the rod away`;
    },
    bite() { setHud('bite', 'Strike!', 'Press <kbd>Space</kbd> or <kbd>Left mouse</kbd>'); },
    fight: startFight,
    reel({ reeling }) { if (fight) fight.reeling = reeling; },
    caught: showCatch,
    hideHud() { fight = null; setHud(null); },
    openSonar(data) { sonar = data; trader = grill = null; page = 'water'; hotspotEndsAt = Date.now() + (data.hotspot?.secondsLeft || 0) * 1000; renderDevice(); },
    openTrader(data) { trader = data; sonar = grill = null; page = 'sell'; renderDevice(); },
    openGrill(data) { grill = data; sonar = trader = null; renderDevice(); },
    cooking({ item, seconds }) {
        if (!grill) return;
        grill.cooking = item;
        renderDevice();
        const startedAt = performance.now();
        const frame = (now) => {
            const bar = byId('cooking-bar');
            if (!bar) return;
            bar.style.width = `${Math.min(100, (now - startedAt) / seconds / 10)}%`;
            cookingFrame = requestAnimationFrame(frame);
        };
        cookingFrame = requestAnimationFrame(frame);
    },
    openAdmin(data) {
        admin = data;
        byId('admin-id').value = data.id;
        byId('admin-level').max = data.levels.length;
        byId('admin-edit').classList.add('hidden');
        byId('admin').classList.remove('hidden');
    },
    adminPlayer(player) {
        if (!admin || Number(byId('admin-id').value) !== player.id) return;
        admin.player = player;
        byId('admin-name').textContent = `${player.name}, ${player.catches} fish landed`;
        byId('admin-xp').value = player.xp;
        byId('admin-level').value = levelOf(player.xp);
        drawAdminSteps();
        byId('admin-edit').classList.remove('hidden');
    },
    updateTrader(data) { if (trader) { trader = data; renderDevice(); } },
};

window.addEventListener('message', ({ data }) => HANDLERS[data?.action]?.(data.data || {}));
