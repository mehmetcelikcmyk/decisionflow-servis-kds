# DecisionFlow GüvenServis - Flutter Android APK Docker Builder
# Kullanım (mobile klasöründe):
#   docker build --output type=local,dest=./apk_out .
# Çıktı: ./apk_out/decisionflow-mobile-release.apk

FROM ghcr.io/cirruslabs/flutter:stable AS builder

WORKDIR /app

# Bağımlılıkları önbellekle
COPY pubspec.yaml pubspec.lock ./
RUN flutter pub get

# Uygulama kaynak kodunu kopyala ve release APK derle
COPY . .
RUN flutter build apk --release

# Derlenen APK'yı temiz bir aşama ile dışa aktar
FROM scratch AS export
COPY --from=builder /app/build/app/outputs/flutter-apk/app-release.apk /decisionflow-mobile-release.apk
