'use strict';

// "Bu hızla limit yeter mi?" Pencerenin başından ölçüm anına kadarki ortalama
// hız ileriye uzatılır. Panel (tarayıcı) ve testler aynı dosyayı kullanır.
(() => {
  const HOUR = 3_600_000;
  const WINDOWS = { five_hour: 5 * HOUR, seven_day: 7 * 24 * HOUR };

  function span(ms) {
    const hours = ms / HOUR;
    if (hours >= 22) return `${Math.max(1, Math.round(hours / 24))} gün`;
    if (hours >= 1) return `${Math.round(hours)} saat`;
    return `${Math.max(1, Math.round(ms / 60_000))} dakika`;
  }

  /**
   * used: kullanılan yüzde · resetsAt / at (ölçüm anı) / now: milisaniye
   * state: done | unknown | enough | short. short'ta early (ne kadar önce biter)
   * ve cut (yetmesi için harcamayı yüzde kaç azaltmalı) döner.
   */
  function pace({ key, used, resetsAt, at, now = Date.now() }) {
    const length = WINDOWS[key];
    const timeLeft = resetsAt && length ? Math.min(1, Math.max(0, (resetsAt - now) / length)) : null;
    const result = (state, extra = {}) => ({ state, timeLeft, ...extra });

    if (used >= 100) return result('done');
    if (timeLeft === null) return result('unknown');
    if (used <= 0) return result('enough');
    const elapsed = length - (resetsAt - at);
    // Pencerenin ilk onda birinde ortalama hız yanıltır.
    if (elapsed < length / 10) return result('unknown');

    const rate = used / elapsed;
    const early = resetsAt - (at + (100 - used) / rate);
    if (early <= 0) return result('enough');
    const needed = (100 - used) / (resetsAt - at);
    return result('short', { early, cut: Math.min(95, Math.max(5, Math.round((1 - needed / rate) * 20) * 5)) });
  }

  const api = { pace, span };
  if (typeof module !== 'undefined') module.exports = api;
  else window.limitPace = api;
})();
