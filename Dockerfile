FROM node:22-bookworm-slim
WORKDIR /app
COPY dwelgram-web/package.json ./
RUN npm install --omit=dev --no-audit --no-fund
COPY dwelgram-web/ ./
COPY Telegram/Telegram-iOS/Resources/*.tgs /app/original-assets/
RUN node sync-assets.mjs && npm run check
ENV NODE_ENV=production
CMD ["npm","start"]
