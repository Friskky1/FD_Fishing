// The reeling fight, without any drawing so it can be tested on its own (node loads it too).
// Tension runs from 0 to 100. Reeling raises it, resting lowers it, and a running fish does both faster.
const FIGHT_STYLES = {
    // seconds: [shortest, longest]. pull = how much harder than its strength it pulls during a run
    steady: { run: [1.2, 2.0], rest: [1.6, 2.6], pull: 0.9 },
    runner: { run: [2.0, 3.2], rest: [1.8, 2.8], pull: 1.0 },
    jerker: { run: [0.5, 0.9], rest: [0.7, 1.4], pull: 1.25 },
    brawler: { run: [1.4, 2.4], rest: [0.9, 1.5], pull: 1.05 },
};

class Fight {
    // options: { distance, strength, behaviour, reelSpeed, slackSeconds }, random() returns 0 up to 1
    constructor(options, random = Math.random) {
        this.options = options;
        this.random = random;
        this.style = FIGHT_STYLES[options.behaviour] || FIGHT_STYLES.steady;
        this.line = options.distance;
        this.tension = 35;
        this.slack = 0;
        this.reeling = false;
        this.running = false;
        this.stateLeft = this.pick(this.style.rest);
        this.result = null; // 'landed' | 'snapped' | 'escaped'
    }

    pick([shortest, longest]) {
        return shortest + (longest - shortest) * this.random();
    }

    update(seconds) {
        if (this.result) return this.result;
        const { strength, reelSpeed, distance, slackSeconds } = this.options;
        this.stateLeft -= seconds;
        if (this.stateLeft <= 0) {
            this.running = !this.running;
            this.stateLeft = this.pick(this.running ? this.style.run : this.style.rest);
        }
        const pull = this.running ? strength * this.style.pull : 0;
        if (this.reeling) {
            this.tension += (14 + strength * 9 + pull * 26) * seconds;
            this.line -= reelSpeed * (this.running ? 0.35 : 1) * seconds;
        } else {
            this.tension -= (40 - Math.min(26, pull * 11)) * seconds;
            this.line = Math.min(distance * 1.4, this.line + pull * 1.3 * seconds);
        }
        this.tension = Math.max(0, this.tension);
        this.slack = this.tension < 6 ? this.slack + seconds : 0;

        if (this.tension >= 100) this.result = 'snapped';
        else if (this.slack >= slackSeconds) this.result = 'escaped';
        else if (this.line <= 0) this.result = 'landed';
        return this.result;
    }
}

if (typeof module !== 'undefined') module.exports = { Fight, FIGHT_STYLES };
