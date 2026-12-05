FROM node:22-alpine AS build
WORKDIR /opt/privacylens
COPY package*.json ./
RUN if [ -f package-lock.json ]; then npm ci; else npm install; fi
COPY tsconfig.json ./
COPY src ./src
RUN npm run build

FROM node:22-alpine
ENV NODE_ENV=production PORT=8080
WORKDIR /opt/privacylens
COPY --from=build /opt/privacylens/package*.json ./
RUN npm ci --omit=dev
COPY --from=build /opt/privacylens/dist ./dist
COPY public ./public
USER node
EXPOSE 8080
CMD ["node", "dist/server.js"]
