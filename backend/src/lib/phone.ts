/** Normalise Iraqi phone numbers to local 07XXXXXXXXX format. */
export function normalizePhone(input: string): string {
  let p = input.replace(/[^\d+]/g, '');
  // convert Arabic-Indic digits
  p = p.replace(/[٠-٩]/g, (d) => String(d.charCodeAt(0) - 0x0660));
  if (p.startsWith('+')) p = p.slice(1);
  if (p.startsWith('00')) p = p.slice(2);
  if (p.startsWith('964')) p = '0' + p.slice(3);
  if (p.length === 10 && p.startsWith('7')) p = '0' + p;
  return p;
}

export function isValidPhone(p: string) {
  return /^07\d{9}$/.test(p);
}
