# Stage 1: Build the Rust binary
FROM rust:1-slim-bookworm AS builder

WORKDIR /usr/src/cloudguard

# Install OpenSSL/build dependencies if needed
RUN apt-get update && apt-get install -y pkg-config libssl-dev && rm -rf /var/lib/apt/lists/*

# Copy manifests first to cache dependency compilation
COPY Cargo.toml Cargo.lock* ./
RUN mkdir src && echo "fn main() {}" > src/main.rs
RUN cargo build --release
RUN rm -rf src

# Copy actual source code and migrations, then build the real binary
COPY src ./src
COPY migrations ./migrations
RUN touch src/main.rs && cargo build --release

# Stage 2: Minimal production runtime image
FROM debian:bookworm-slim

RUN apt-get update && apt-get install -y ca-certificates curl && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# Copy the compiled binary and migrations from the builder stage
COPY --from=builder /usr/src/cloudguard/target/release/cloudguard /app/cloudguard
COPY --from=builder /usr/src/cloudguard/migrations /app/migrations

# Run as a non-root user for security best practices
RUN useradd -m appuser
USER appuser

EXPOSE 8080

CMD ["/app/cloudguard"]

