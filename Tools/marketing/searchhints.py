#!/usr/bin/env python3
"""App Store search suggestions (US): what people actually type.

Prints the autocomplete suggestions the App Store shows for each prefix, so a term can be checked before it
takes a place in the subtitle or keyword field (docs/marketing/app-store/1.1.2-listing.md used it on Dec 9:
"harmonic m" suggests only physics apps, so "harmonic mixing" is barely typed).

Usage: python3 -I Tools/marketing/searchhints.py "dj s" "dj pr" "song key"
No account or key. The storefront header (143441 = US) is required, or the endpoint answers empty.
"""
import plistlib
import sys
import urllib.parse
import urllib.request

URL = "https://search.itunes.apple.com/WebObjects/MZSearchHints.woa/wa/hints?clientApplication=Software&term="
HEADERS = {"User-Agent": "AppStore/3.0 iOS/18.0 model/iPhone16,1", "X-Apple-Store-Front": "143441-1,29"}


def hints(term):
    req = urllib.request.Request(URL + urllib.parse.quote(term), headers=HEADERS)
    data = plistlib.loads(urllib.request.urlopen(req, timeout=10).read())
    return [h.get("term") for h in data.get("hints", [])]


if __name__ == "__main__":
    for t in sys.argv[1:]:
        try:
            print(f"{t!r}: " + " | ".join(hints(t)))
        except Exception as e:  # network or format change
            print(f"{t!r}: error {e}")
