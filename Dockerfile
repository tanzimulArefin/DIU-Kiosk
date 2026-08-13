# =========================================================
# STAGE 1 — BUILD REACT FRONTEND
# =========================================================
FROM node:24-bookworm-slim AS frontend-build

WORKDIR /workspace/frontend

COPY frontend/package*.json ./

RUN if [ -f package-lock.json ]; then \
        npm ci; \
    else \
        npm install; \
    fi

COPY frontend/ ./

RUN npm run build


# =========================================================
# STAGE 2 — BUILD SPRING BOOT
# =========================================================
FROM eclipse-temurin:17-jdk-jammy AS backend-build

WORKDIR /workspace/backend

COPY backend/.mvn .mvn
COPY backend/mvnw .
COPY backend/pom.xml .

RUN sed -i 's/\r$//' mvnw \
    && chmod +x mvnw \
    && ./mvnw -B -DskipTests dependency:go-offline

COPY backend/src ./src

# Always use the newly generated React production build.
RUN rm -rf src/main/resources/static \
    && mkdir -p src/main/resources/static

COPY --from=frontend-build \
    /workspace/frontend/dist/ \
    ./src/main/resources/static/

RUN ./mvnw -B -DskipTests clean package


# =========================================================
# STAGE 3 — FINAL RUNTIME IMAGE
# =========================================================
FROM eclipse-temurin:17-jre-jammy

RUN apt-get update \
    && DEBIAN_FRONTEND=noninteractive \
       apt-get install -y --no-install-recommends \
       libreoffice-writer \
       fontconfig \
       fonts-dejavu-core \
       fonts-liberation \
    && rm -rf /var/lib/apt/lists/*

RUN useradd \
    --create-home \
    --uid 10001 \
    kiosk

WORKDIR /app

COPY --from=backend-build \
    --chown=kiosk:kiosk \
    /workspace/backend/target/*.jar \
    /app/app.jar

ENV SOFFICE_PATH=/usr/bin/soffice

# Render Free only has 512 MB RAM.
# Leave memory available for LibreOffice conversions.
ENV JAVA_TOOL_OPTIONS="-XX:MaxRAMPercentage=55 -XX:InitialRAMPercentage=20 -XX:+UseSerialGC"

USER kiosk

EXPOSE 10000

ENTRYPOINT ["java", "-jar", "/app/app.jar"]