# Multi-stage Dockerfile for VoiceForge Studio
FROM node:20-alpine AS builder

# Install build tools and ffmpeg
RUN apk add --no-cache ffmpeg python3 make g++

WORKDIR /app

# Copy root and package manifests
COPY package.json ./
COPY client/package.json ./client/
COPY server/package.json ./server/

# Install dependencies
RUN npm install
RUN npm --prefix client install
RUN npm --prefix server install

# Copy source code
COPY client ./client
COPY server ./server
COPY shared ./shared

# Build frontend and backend
RUN npm --prefix client run build
RUN npm --prefix server run build

# Production Runner Stage
FROM node:20-bookworm-slim AS runner

# Install system ffmpeg + fontconfig/DejaVu fonts for libass ASS subtitle burn-in
RUN apt-get update && apt-get install -y --no-install-recommends ffmpeg fontconfig fonts-dejavu-core python3 python3-venv libsndfile1 curl ca-certificates && rm -rf /var/lib/apt/lists/*

WORKDIR /app
ENV NODE_ENV=production
ENV PORT=5000
ENV ASR_PROVIDER_PRIORITY=groq,openai,fish_audio,local
ENV PYTHON_PATH=/opt/venv/bin/python
ENV PATH="/opt/venv/bin:${PATH}"

# Install production dependencies for server
COPY package.json ./
COPY server/package.json ./server/
RUN npm --prefix server install --omit=dev

# Install Python TTS, cloning, transcription, and image-generation workers.
COPY server/requirements.txt ./server/requirements.txt
RUN python3 -m venv /opt/venv && /opt/venv/bin/pip install --no-cache-dir -r ./server/requirements.txt

# Copy compiled artifacts from builder
COPY --from=builder /app/client/dist ./client/dist
COPY --from=builder /app/server/dist ./server/dist

# Fetch Kokoro int8 model assets from the upstream release and verify their checksums.
RUN mkdir -p /app/server/models/kokoro \
    && curl --fail --location --retry 3 --silent --show-error https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.1/kokoro-v1.0.int8.onnx --output /app/server/models/kokoro/kokoro-v1.0.onnx \
    && echo "ae315a79b623f244700e4afb9246c46a26066782e049ba174bf3ba433970ee9c  /app/server/models/kokoro/kokoro-v1.0.onnx" | sha256sum --check - \
    && curl --fail --location --retry 3 --silent --show-error https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.1/voices-v1.0.bin --output /app/server/models/kokoro/voices-v1.0.bin \
    && echo "bca610b8308e8d99f32e6fe4197e7ec01679264efed0cac9140fe9c29f1fbf7d  /app/server/models/kokoro/voices-v1.0.bin" | sha256sum --check -

# Ensure temporary storage directory exists
RUN mkdir -p /app/temp_storage /app/data

EXPOSE 5000

CMD ["node", "server/dist/server/src/index.js"]
