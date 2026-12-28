/** Where the application lives on the site; only "/" and "/login" stand outside of it. Comes from `base` in vite.config.js. */
export const appRoot = import.meta.env.BASE_URL.replace(/\/$/, '');
