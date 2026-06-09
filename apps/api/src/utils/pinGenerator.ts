/** Generate a random 6-digit PIN for new staff accounts. */
export function generateRandomPin(): string {
  return String(Math.floor(100000 + Math.random() * 900000))
}
