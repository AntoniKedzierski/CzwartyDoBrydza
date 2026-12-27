/** Multiples of three, so that everybody has the bot for a partner equally often. */
export const roundOptions = Array.from({ length: 10 }, (_, index) => String(3 * (index + 1))).map((rounds) => ({ value: rounds, label: rounds }));
