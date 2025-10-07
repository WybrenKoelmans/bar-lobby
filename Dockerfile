FROM node:22.18.0

WORKDIR /app

# Install required system dependencies
COPY package*.json ./
RUN npm install

COPY . .

CMD ["npm", "test"]
