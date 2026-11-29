# ---------- Estágio 1: build do frontend (Svelte) ----------
FROM node:26-alpine AS fe-builder
WORKDIR /app/pkg/web
COPY pkg/web ./
ARG PUBLIC_BACKEND_ENDPOINT=""
ENV PUBLIC_BACKEND_ENDPOINT=${PUBLIC_BACKEND_ENDPOINT}
ARG PUBLIC_BACKEND_WS_ENDPOINT=""
ENV PUBLIC_BACKEND_WS_ENDPOINT=${PUBLIC_BACKEND_WS_ENDPOINT}
RUN npm install && npm run build

# ---------- Estágio 2: build do backend (Go) ----------
FROM golang:1.27-alpine AS builder
WORKDIR /app
COPY . ./
COPY --from=fe-builder /app/pkg/web/build /app/pkg/web/build
# CGO desabilitado -> binário estático, pode rodar em imagem mínima
RUN CGO_ENABLED=0 go build -o /bin/quickpizza ./cmd

# ---------- Estágio 3: imagem final (mínima) ----------
FROM gcr.io/distroless/static-debian13
COPY --from=builder /bin/quickpizza /bin/quickpizza
EXPOSE 3333
ENTRYPOINT ["/bin/quickpizza"]
