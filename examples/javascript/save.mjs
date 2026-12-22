import { writeFile } from "node:fs/promises";
import process from "node:process";

const [link, media] = process.argv.slice(2);
if (!link) {
  console.error("usage: node save.mjs <post-link> [media]");
  process.exit(2);
}

let base = process.env.TUCKAWAY_URL || "https://tuckaway.ie";
while (base.endsWith("/")) {
  base = base.slice(0, -1);
}

function failFromResponse(status, headers, bodyText) {
  if (status === 429) {
    console.error(`retry after ${headers.get("retry-after")} seconds`);
    process.exit(1);
  }
  const contentType = headers.get("content-type") || "";
  if (contentType.includes("application/problem+json")) {
    let detail = bodyText;
    try {
      detail = JSON.parse(bodyText).detail || bodyText;
    } catch {
      detail = bodyText;
    }
    console.error(detail);
    process.exit(1);
  }
  console.error(`request failed with HTTP ${status}`);
  process.exit(1);
}

function filenameFromDisposition(header) {
  if (!header) return "";
  const marker = 'filename="';
  const start = header.indexOf(marker);
  if (start < 0) return "";
  const valueStart = start + marker.length;
  const end = header.indexOf('"', valueStart);
  if (end < 0) return "";
  return header.slice(valueStart, end);
}

const saveUrl = new URL(`${base}/api/v1/save`);
saveUrl.searchParams.set("url", link);
if (media) saveUrl.searchParams.set("media", media);

const saveRes = await fetch(saveUrl, { redirect: "manual" });
const saveBody = await saveRes.text();
if (saveRes.status !== 303) {
  failFromResponse(saveRes.status, saveRes.headers, saveBody);
}

const post = JSON.parse(saveBody);
const location = saveRes.headers.get("location") || "";
if (!location) {
  console.error("missing Location header in save answer");
  process.exit(1);
}

let filename = "";
for (const item of post.media || []) {
  if (item.url === location) {
    filename = item.filename || "";
    break;
  }
}

const fileUrl = location.startsWith("http://") || location.startsWith("https://") ? location : `${base}${location}`;
const fileRes = await fetch(fileUrl);
if (fileRes.status !== 200) {
  const errorBody = await fileRes.text();
  failFromResponse(fileRes.status, fileRes.headers, errorBody);
}

if (!filename) {
  filename = filenameFromDisposition(fileRes.headers.get("content-disposition"));
}
const name = filename.split("/").pop();
if (!name || name === "." || name === "..") {
  console.error("missing file name in answer");
  process.exit(1);
}

const bytes = new Uint8Array(await fileRes.arrayBuffer());
if (bytes.length === 0) {
  console.error("empty file in answer");
  process.exit(1);
}
await writeFile(name, bytes);
console.log(`saved ${name}`);
