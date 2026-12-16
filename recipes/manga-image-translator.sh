#!/usr/bin/env bash
# Manga Image Translator, run from its Docker image on the CPU in its local
# (batch) mode. A plain picture with a line of English text is made first, then
# translated to Japanese with the project's ChatGPT translator. The key is given
# the documented way, OPENAI_API_KEY in the environment.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
IMG=zyddnys/manga-image-translator:main
mkdir -p pages out && chmod 777 pages out
docker run --rm --network none --entrypoint python -v "$PWD/pages:/pages" "$IMG" -c "
import glob
from PIL import Image, ImageDraw, ImageFont
im = Image.new('RGB', (900, 1200), 'white'); d = ImageDraw.Draw(im)
f = ImageFont.truetype(sorted(glob.glob('/app/fonts/*.ttf') + glob.glob('/app/fonts/*.ttc'))[0], 64)
d.ellipse((120, 120, 780, 520), outline='black', width=6)
d.text((200, 230), 'HELLO THERE', fill='black', font=f); d.text((200, 330), 'MY FRIEND', fill='black', font=f)
im.save('/pages/page.png')"
echo '{"translator":{"translator":"chatgpt","target_lang":"JPN"}}' > pages/config.json
docker run --rm --name manga --network "$PROBE_NET" --ipc=host -e OPENAI_API_KEY="$OPENAI_API_KEY" \
  -v "$PWD/pages:/app/pages" -v "$PWD/out:/app/out" \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e SSL_CERT_FILE=/probe-ca.crt -e REQUESTS_CA_BUNDLE=/probe-ca.crt \
  "$IMG" local -v -i=/app/pages/page.png -o=/app/out --config-file=/app/pages/config.json 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | tail -40 | cut -c1-260
exit 0
