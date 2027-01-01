// For a page before its own scripts: keeps what goes into the loudspeaker. TAP.start(), then TAP.stop() → [[rate, both sides as base64 of Float32], …].
export const TAP = `(() => {
  const connect = AudioNode.prototype.connect, taps = [];
  const code = URL.createObjectURL(new Blob(["registerProcessor('tap', class extends AudioWorkletProcessor { process([a]) { if (a[0]) this.port.postMessage([a[0].slice(), (a[1] ?? a[0]).slice()]); return true; } })"], { type: 'text/javascript' }));
  AudioNode.prototype.connect = function (to, ...how) {
    if (to === this.context.destination && !this.tapped) {
      this.tapped = true;
      const tap = { rate: this.context.sampleRate, on: false, parts: [] };
      taps.push(tap);
      this.context.audioWorklet.addModule(code).then(() => {
        const node = new AudioWorkletNode(this.context, 'tap', { numberOfOutputs: 0, channelCount: 2, channelCountMode: 'explicit' });
        node.port.onmessage = ({ data }) => { if (tap.on) tap.parts.push(data); };
        connect.call(this, node);
      });
    }
    return connect.call(this, to, ...how);
  };
  window.TAP = {
    start() { for (const t of taps) { t.parts = []; t.on = true; } },
    stop() {
      return taps.map((t) => {
        t.on = false;
        const all = new Float32Array(t.parts.length * 256);
        t.parts.forEach(([l, r], i) => { for (let k = 0; k < 128; k++) { all[256 * i + 2 * k] = l[k]; all[256 * i + 2 * k + 1] = r[k]; } });
        let s = ''; const b = new Uint8Array(all.buffer);
        for (let i = 0; i < b.length; i += 32768) s += String.fromCharCode.apply(null, b.subarray(i, i + 32768));
        return [t.rate, btoa(s)];
      });
    },
  };
})()`;
