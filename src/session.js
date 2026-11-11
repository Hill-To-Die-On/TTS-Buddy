import { randomUUID } from 'node:crypto';
import { validateSnapshot } from './player.js';
import { defaultResources } from './resources.js';

// What Signal Run needs from the PC once its table is loaded (docs/resource-awareness.md, decision 8).
export const signalRunResources = Object.freeze({ ...defaultResources });

export class Session {
  // strain (optional) watches the game while Buddy plays: two slow table calls in a row, or low graphics memory
  // before a model is asked, pause Buddy once with the reason in this.reason.
  constructor(bridge, choose, onSnapshot = () => {}, { explain, strain } = {}) {
    this.bridge = bridge;
    this.choose = choose;
    this.onSnapshot = onSnapshot;
    this.explain = explain;
    this.strain = strain;
    this.taught = new Set();
    this.mode = 'running';
    this.generation = 0;
    this.reason = undefined;
  }

  pause(reason) {
    this.mode = 'paused';
    this.generation++;
    this.reason = reason;
  }

  resume() {
    this.mode = 'running';
    this.generation++;
    this.reason = undefined;
    this.strain?.reset();
  }

  // Every table call is timed, so a struggling game pauses Buddy before it sends anything more.
  async request(message) {
    if (!this.strain) return this.bridge.request(message);
    const started = this.strain.now();
    try {
      return await this.bridge.request(message);
    } finally {
      const reason = this.strain.call(this.strain.now() - started);
      if (reason && this.mode === 'running') this.pause(reason);
    }
  }

  async turn() {
    if (this.mode !== 'running') return;
    const generation = this.generation;
    // Graphics memory is read every few seconds while Buddy plays (decision 9), not only before a move.
    const short = await this.strain?.memory();
    if (short) {
      this.pause(short);
      return;
    }
    try {
      const inspection = await this.request({
        protocol: 1, type: 'inspect', requestId: randomUUID(),
      });
      const snapshot = validateSnapshot(inspection.snapshot);
      this.onSnapshot(snapshot);
      if (snapshot.status === 'tutorial') {
        await this.teach(snapshot.tutorial, generation);
        return;
      }
      if (this.generation !== generation || this.mode !== 'running' ||
          snapshot.phase !== 'playing' || snapshot.activeSeat !== 'buddy' ||
          snapshot.status !== 'running') return;

      const low = await this.strain?.memory();
      if (low) {
        this.pause(low);
        return;
      }
      const actionId = await this.choose(snapshot);
      if (this.generation !== generation || this.mode !== 'running') return;
      if (!snapshot.legalActions.includes(actionId)) throw Error('Invalid decision');

      const result = await this.request({
        protocol: 1, type: 'play', requestId: randomUUID(),
        matchId: snapshot.matchId, revision: snapshot.revision, actionId,
      });
      if (result.result !== 'applied' && this.mode === 'running') this.pause();
    } catch (error) {
      // A desktop assistant that did not answer, or answered badly, says why in pauseMessage.
      if (this.mode === 'running') this.pause(error?.pauseMessage);
    }
  }

  // One explanation per tutorial step. A failure just leaves the lesson text on its own,
  // so it neither pauses Buddy nor retries.
  async teach(step, generation) {
    const key = `${step.id}:${step.stepId}`;
    if (!this.explain || this.taught.has(key)) return;
    const low = await this.strain?.memory();
    if (low) {
      this.pause(low);
      return;
    }
    this.taught.add(key);
    let text;
    try {
      text = await this.explain(step);
    } catch {
      return;
    }
    if (!text || this.generation !== generation || this.mode !== 'running') return;
    try {
      await this.request({ protocol: 1, type: 'teach', requestId: randomUUID(), stepId: step.stepId, text });
    } catch {
      // The table keeps showing the lesson text.
    }
  }
}
