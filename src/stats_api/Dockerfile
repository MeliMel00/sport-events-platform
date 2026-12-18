# L'image ne contient QUE le fichier compilé par esbuild (le SDK AWS est dedans).
FROM node:24-alpine
WORKDIR /app
COPY dist-stats/server.mjs .
# ⑤ ne pas tourner en root : l'image node fournit déjà un utilisateur sans droits
USER node
# ⑥ le port écouté par le serveur
EXPOSE 8080
CMD ["node", "server.mjs"]
