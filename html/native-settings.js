export function nativeText(value) {
  return String(value ?? '').replace(/<[^>]*>/g, '').replace(/~[^~]*~/g, '').replace(/&(amp|lt|gt|quot|apos|nbsp);/g, (_, name) => ({ amp: '&', lt: '<', gt: '>', quot: '"', apos: "'", nbsp: ' ' })[name]).trim();
}

export function nativeRows(snapshot, column) {
  return (snapshot?.columns?.[column] || []).filter(data => Array.isArray(data) && Number.isInteger(data[0]) && data.length >= 7).map(data => {
    const options = data.slice(7).map(nativeText);
    const editable = Number.isInteger(data[2]) && data[2] >= 0 && data[2] < 1000;
    const kind = data[3] === 6 ? 'header' : !editable ? 'action' : data[3] === 1 ? 'select' : [2, 4].includes(data[3]) ? 'range' : 'action';
    const max = kind === 'range' ? Number(data[7]) : options.length - 1;
    return { index: data[0], label: nativeText(data[6]), kind, value: data[4], max, options, enabled: data[5] > 0 && data[5] !== 2, display: data[3] === 1 ? options[data[4]] ?? '' : [2, 4].includes(data[3]) ? `${data[4]} / ${Number(data[7])}` : options[0] || '' };
  });
}
