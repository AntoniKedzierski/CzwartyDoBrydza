import { fileURLToPath, URL } from 'node:url';

import { defineConfig } from 'vite';
import plugin from '@vitejs/plugin-react';
import fs from 'fs';
import path from 'path';
import child_process from 'child_process';
import { env } from 'process';

const baseFolder =
    env.APPDATA !== undefined && env.APPDATA !== ''
        ? `${env.APPDATA}/ASP.NET/https`
        : `${env.HOME}/.aspnet/https`;

// Where the application lives on the site, the same as AppRoot in Program.cs.
const base = '/app/';

// "/" and "/login" stand outside of it, but it is the same client that draws them. Vite would also refuse "/app" without its slash.
const pagesOutsideBase = {
    name: 'pages-outside-base',
    configureServer(server) {
        server.middlewares.use((request, _response, next) => {
            if (/^\/(login|app)?\/?(\?|$)/.test(request.url)) {
                request.url = base;
            }
            next();
        });
    }
};

const certificateName = "cdb.client";
const certFilePath = path.join(baseFolder, `${certificateName}.pem`);
const keyFilePath = path.join(baseFolder, `${certificateName}.key`);

// Only needed when serving locally. Production builds run where the .NET SDK is unavailable (for example the
// node container image), so the certificate and proxy setup must not run at module scope.
function createDevServerConfig() {
    if (!fs.existsSync(baseFolder)) {
        fs.mkdirSync(baseFolder, { recursive: true });
    }

    if (!fs.existsSync(certFilePath) || !fs.existsSync(keyFilePath)) {
        if (0 !== child_process.spawnSync('dotnet', [
            'dev-certs',
            'https',
            '--export-path',
            certFilePath,
            '--format',
            'Pem',
            '--no-password',
        ], { stdio: 'inherit', }).status) {
            throw new Error("Could not create certificate.");
        }
    }

    const target = env.ASPNETCORE_HTTPS_PORT ? `https://localhost:${env.ASPNETCORE_HTTPS_PORT}` :
        env.ASPNETCORE_URLS ? env.ASPNETCORE_URLS.split(';')[0] : 'https://localhost:7222';

    return {
        port: parseInt(env.DEV_SERVER_PORT || '62850'),
        proxy: {
            [`${base}api`]: {
                target,
                secure: false
            },
            // The SignalR hub negotiates over HTTP and then upgrades, so the proxy entry has to allow the upgrade as well.
            [`${base}hubs`]: {
                target,
                secure: false,
                ws: true
            }
        },
        https: {
            key: fs.readFileSync(keyFilePath),
            cert: fs.readFileSync(certFilePath),
        }
    };
}

// https://vitejs.dev/config/
export default defineConfig(({ command }) => ({
    base,
    plugins: [plugin(), pagesOutsideBase],
    resolve: {
        alias: {
            '@': fileURLToPath(new URL('./src', import.meta.url))
        }
    },
    ...(command === 'serve' ? { server: createDevServerConfig() } : {})
}));
