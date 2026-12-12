# BioMech War — Room-Code Matchmaker Server
# Zero-dependency Node.js HTTP server (no npm install required)

FROM node:20-alpine

WORKDIR /app

COPY package.json server.js ./

ENV PORT=8787
EXPOSE 8787

USER node

CMD ["node", "server.js"]
