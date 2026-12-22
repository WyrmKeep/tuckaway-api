#!/usr/bin/env python3
import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def fetch(url):
    request = urllib.request.Request(url, headers={"Accept": "application/json, */*"})
    opener = urllib.request.build_opener(NoRedirect)
    try:
        response = opener.open(request)
    except urllib.error.HTTPError as error:
        response = error
    body = response.read()
    return response.status, response.headers, body


def fail_from_response(status, headers, body):
    if status == 429:
        print(f"retry after {headers.get('Retry-After')} seconds", file=sys.stderr)
        sys.exit(1)
    content_type = headers.get("Content-Type") or ""
    if "application/problem+json" in content_type:
        text = body.decode("utf-8", errors="replace")
        try:
            detail = json.loads(text).get("detail", text)
        except ValueError:
            detail = text
        print(detail, file=sys.stderr)
        sys.exit(1)
    print(f"request failed with HTTP {status}", file=sys.stderr)
    sys.exit(1)


def filename_from_disposition(header):
    if not header:
        return ""
    marker = 'filename="'
    start = header.find(marker)
    if start < 0:
        return ""
    value_start = start + len(marker)
    end = header.find('"', value_start)
    if end < 0:
        return ""
    return header[value_start:end]


def main():
    args = sys.argv[1:]
    if not args or len(args) > 2:
        print("usage: save.py <post-link> [media]", file=sys.stderr)
        sys.exit(2)
    link = args[0]
    media = args[1] if len(args) > 1 else ""
    base = os.environ.get("TUCKAWAY_URL", "https://tuckaway.ie").rstrip("/")
    params = {"url": link}
    if media:
        params["media"] = media
    save_url = f"{base}/api/v1/save?{urllib.parse.urlencode(params)}"
    status, headers, body = fetch(save_url)
    if status != 303:
        fail_from_response(status, headers, body)
    location = headers.get("Location") or ""
    if not location:
        print("missing Location header in save answer", file=sys.stderr)
        sys.exit(1)
    post = json.loads(body.decode("utf-8"))
    filename = ""
    for item in post.get("media", []):
        if item.get("url") == location:
            filename = item.get("filename", "")
            break
    file_url = location if location.startswith(("http://", "https://")) else base + location
    file_status, file_headers, file_body = fetch(file_url)
    if file_status != 200:
        fail_from_response(file_status, file_headers, file_body)
    if not filename:
        filename = filename_from_disposition(file_headers.get("Content-Disposition"))
    filename = filename.split("/")[-1]
    if not filename or filename in (".", ".."):
        print("missing file name in answer", file=sys.stderr)
        sys.exit(1)
    if not file_body:
        print("empty file in answer", file=sys.stderr)
        sys.exit(1)
    with open(filename, "wb") as output:
        output.write(file_body)
    print(f"saved {filename}")


if __name__ == "__main__":
    main()
