FROM nginx:alpine

# Remove default nginx config
RUN rm /etc/nginx/conf.d/default.conf

# Copy custom nginx config and static content
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY index.html /usr/share/nginx/html/index.html

# Certs are mounted at runtime from the host: /opt/docker-web/certs → /etc/nginx/certs
EXPOSE 443
