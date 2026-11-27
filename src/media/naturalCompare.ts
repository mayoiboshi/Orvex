function compareText(a: string, b: string): number {
  return a < b ? -1 : a > b ? 1 : 0;
}

/** Compare digit runs as unbounded decimal strings for stable natural sorting. */
export function naturalCompare(a: string, b: string): number {
  const left = a.toLowerCase().match(/\d+|\D+/g) ?? [];
  const right = b.toLowerCase().match(/\d+|\D+/g) ?? [];
  const sharedLength = Math.min(left.length, right.length);

  for (let index = 0; index < sharedLength; index += 1) {
    const x = left[index];
    const y = right[index];
    let result: number;
    if (/^\d/.test(x) && /^\d/.test(y)) {
      const normalizedX = x.replace(/^0+(?=\d)/, '');
      const normalizedY = y.replace(/^0+(?=\d)/, '');
      result =
        normalizedX.length < normalizedY.length
          ? -1
          : normalizedX.length > normalizedY.length
            ? 1
            : compareText(normalizedX, normalizedY);
    } else {
      result = compareText(x, y);
    }
    if (result !== 0) return result;
  }

  const lengthResult =
    left.length < right.length ? -1 : left.length > right.length ? 1 : 0;
  return lengthResult === 0 ? compareText(a, b) : lengthResult;
}
