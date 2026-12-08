'use strict';

const nf = (digits) => new Intl.NumberFormat('tr-TR', { maximumFractionDigits: digits });

function tokens(n) {
  if (n >= 1e9) return `${nf(1).format(n / 1e9)} Mr`;
  if (n >= 1e6) return `${nf(1).format(n / 1e6)} Mn`;
  if (n >= 1e3) return `${nf(0).format(n / 1e3)} bin`;
  return nf(0).format(n);
}

function money(n) {
  return `$${nf(n >= 100 ? 0 : 2).format(n)}`;
}

module.exports = { tokens, money };
