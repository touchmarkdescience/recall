type NamedContact = { id: string; name: string };

export function matchExtractedContact(name: string, contacts: NamedContact[]): string | null {
  const key = (value: string) => value.normalize('NFC').trim().toLowerCase().replace(/\s+/gu, ' ');
  const expected = key(name);
  if (!expected) return null;
  const [match, duplicate] = contacts.filter(contact => key(contact.name) === expected);
  return match && !duplicate ? match.id : null;
}
