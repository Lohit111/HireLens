FROM ghcr.io/cirruslabs/flutter:stable AS build
WORKDIR /src
COPY pubspec.yaml pubspec.lock* ./
RUN flutter pub get
COPY lib lib
COPY web web
RUN flutter build web --release --no-pub

FROM nginx:alpine
COPY --from=build /src/build/web /usr/share/nginx/html
