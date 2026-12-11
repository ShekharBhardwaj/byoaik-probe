# The browser the probe drives: Playwright's Chromium, in a container that sits
# on the watched network like any other, so every request the page makes is
# recorded the same way.
FROM mcr.microsoft.com/playwright:v1.66.0-noble
WORKDIR /probe
RUN npm init -y > /dev/null && npm install --silent playwright@1.66.0
COPY drive.mjs .
