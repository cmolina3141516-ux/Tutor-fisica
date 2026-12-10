# Profesores IA del Equipo Nova. Un solo programa para todos: TUTOR_SUBJECT decide el profesor.
# Se despliega en Cloud Run, en el proyecto de Nova School (nova-school-f4f9c). Sin dependencias de npm.
FROM node:24-slim
WORKDIR /app
COPY . .
ENV NODE_ENV=production
USER node
CMD ["node", "server.js"]
