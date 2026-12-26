# Stage 1: build the Flutter web app
FROM ghcr.io/cirruslabs/flutter:stable AS build
WORKDIR /app
COPY flutter_pos/ .
RUN flutter pub get
RUN dart run sqflite_common_ffi_web:setup
RUN flutter build web --base-href / --no-web-resources-cdn

# Stage 2: serve the built files with nginx
FROM nginx:alpine
COPY --from=build /app/build/web /usr/share/nginx/html
# Single-page app fallback so deep links work
RUN printf 'server {\n  listen 80;\n  root /usr/share/nginx/html;\n  index index.html;\n  location / {\n    try_files $uri $uri/ /index.html;\n  }\n}\n' > /etc/nginx/conf.d/default.conf
EXPOSE 80
CMD ["nginx", "-g", "daemon off;"]
