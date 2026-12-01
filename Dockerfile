FROM node:16-alpine AS builder
WORKDIR /app
ENV SKIP_PREFLIGHT_CHECK=true
COPY package*.json ./
RUN npm install
RUN rm -rf node_modules/eslint \
 && mkdir -p node_modules/eslint-plugin-flowtype/node_modules \
 && cp -r node_modules/react-scripts/node_modules/eslint node_modules/eslint-plugin-flowtype/node_modules/eslint \
 && ln -s /app/node_modules/sass node_modules/node-sass
COPY . .
RUN npm run build

FROM node:16-alpine
WORKDIR /app
RUN npm install -g serve && npm cache clean --force
COPY --from=builder --chown=node:node /app/build ./build
USER node
EXPOSE 3000
HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
  CMD wget -q --spider http://127.0.0.1:3000/ || exit 1
CMD ["serve", "-s", "build", "-l", "3000"]
