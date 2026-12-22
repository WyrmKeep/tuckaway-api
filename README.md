<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/tuck-banner-dark.svg">
    <img src="assets/tuck-banner-light.svg" width="880" height="275" alt="Tuck, a small sleepy dormouse with a satchel, holds a stamp with a play sign. Beside him, a keepsake box holds a music stamp and a photo stamp, and a tag with two curly brackets hangs from it.">
  </picture>
</p>

# Tuckaway API

Save public TikTok, Instagram and X posts from your own code, or let your AI assistant do it. It is free, and you need no account and no key.

You send a link. You get the video as an MP4, the sound as an MP3, or the photos.

> [!NOTE]
> [tuckaway.ie](https://tuckaway.ie) opens to the public very soon. Until then, these examples get no answer.

## Save your first video

You need only `curl`. Paste this into a terminal:

```sh
curl -LOJ -G https://tuckaway.ie/api/v1/save \
  --data-urlencode "url=https://www.tiktok.com/@nike/video/7720322846550969613"
```

A video file lands in the folder you are in, named after the post:

```text
Ash is always number 1. @Aryna Sabalenka #fyp #tennis - nike - TikTok.mp4
```

Now change the link to any public post. On Windows, use PowerShell, put the command on one line without the `\`, and write `curl.exe` in place of `curl`.

**Want only the sound?** Add `-d media=audio`:

```sh
curl -LOJ -G https://tuckaway.ie/api/v1/save -d media=audio \
  --data-urlencode "url=https://x.com/netflix/status/2008886339157037311"
```

## Look before you save

Ask what a post offers, then pick one file. This needs [jq](https://jqlang.org).

```sh
curl -sG https://tuckaway.ie/api/v1/posts \
  --data-urlencode "url=https://www.tiktok.com/@nike/video/7720322846550969613" |
  jq -r '.media[] | "\(.kind)  \(.url)"'
```

```text
video  /api/v1/posts/video/7720322846550969613/files/video
video-hd  /api/v1/posts/video/7720322846550969613/files/video-hd
audio  /api/v1/posts/video/7720322846550969613/files/audio
captions  /api/v1/posts/video/7720322846550969613/files/captions
```

Put `https://tuckaway.ie` in front of a `url` and download it. The answer also holds the caption, the creator, the length, the cover picture and a good file name for each file.

## Use it in your code

```sh
git clone https://github.com/WyrmKeep/tuckaway-api.git
cd tuckaway-api
```

Pick your language. Each example takes a link, and you can add the kind of file you want:

```sh
node examples/javascript/save.mjs "<link>" audio
python3 examples/python/save.py "<link>" audio
examples/curl/save.sh "<link>" audio
```

JavaScript runs on Node 20 or newer, Bun or Deno. Python needs version 3, and the shell script needs `curl` and `jq`. There is nothing else to install. Every example is one short file that you can copy into your project. It names the saved file for you and tells you in plain words when something goes wrong.

## Give it to your AI assistant

Tuckaway is also an [MCP](https://modelcontextprotocol.io) server, so an assistant can find and save posts by itself.

In Claude Code, run this once:

```sh
claude mcp add --transport http tuckaway https://tuckaway.ie/mcp
```

Then ask for what you want, for example: *"Get me the sound of this TikTok"*, with the link.

For another assistant, add this to its MCP settings ([the same file](examples/mcp/config.json)):

```json
{"mcpServers":{"tuckaway":{"type":"http","url":"https://tuckaway.ie/mcp"}}}
```

| Tool | What it does |
| --- | --- |
| `find_post` | Finds a post from a link and lists its files |
| `get_file` | Gives the address of one file |
| `list_creator_posts` | Lists the recent posts of a TikTok account |

## What you can save

| From | You can save |
| --- | --- |
| **TikTok** | Video, HD video, sound, photos and captions |
| **Instagram** | Video, HD video, sound and photos |
| **X** | Video, sound, photos and GIFs |

In `media`, write `video`, `video-hd`, `audio`, `photos`, `gif` or `captions`. Several photos arrive as one zip file. On X, `video` is already the best copy.

Tuckaway never signs in. It cannot save private posts or stories, live streams, or videos over 1 GB.

## Limits

You can look up **30 posts in 60 seconds**. Downloading the files of a post you just found costs nothing extra. Every answer tells you how many lookups are left:

```text
RateLimit: "find";a=29;w=60
```

Over the limit, you get HTTP 429. Wait the number of seconds in `Retry-After`, then go on.

## When something goes wrong

Every error is JSON with a `type` for your code and a `detail` sentence for a person. The `type` starts with `/problems/`, followed by one of these names:

| Error | What to do |
| --- | --- |
| `unsupported-link` | Send a link to a public TikTok, Instagram or X post |
| `private-or-removed` | The post is private or gone. Try another |
| `no-such-file` | The post has no file of that kind. Look at its `media` list |
| `too-many-requests` | Wait for `Retry-After` seconds |
| `offline` or `platform-slow` | Try again in a moment |

<details>
<summary><b>Show the other errors</b></summary>
<br>

| Error | What it means |
| --- | --- |
| `unknown-media` | `media` is not one of the kinds above |
| `bad-handle` | The account name breaks TikTok's rules for names |
| `post-link` | `list_creator_posts` got a link to a post. Use `find_post` |
| `profile-link` | The link is an account. Use `list_creator_posts` |
| `account-private-or-missing` | The account is private or does not exist |
| `stories-need-login` | The link is a story, and stories need a sign-in |
| `login-required` | The platform shows the post only to signed-in people |
| `not-saveable` | The post is live, not out yet, protected or over 1 GB |
| `blocked` | The post was blocked at the request of its rights holder |
| `internal` | Something failed at Tuckaway. Try again |

</details>

## In this repository

| Path | What it is |
| --- | --- |
| [`examples/`](examples) | Ready-to-run examples for the shell, JavaScript, Python and MCP |
| [`openapi.json`](openapi.json) | The full API description. Load it into Postman, or generate a client from it |
| [`llms.txt`](llms.txt) | A short summary for AI assistants |
| [`scripts/check.sh`](scripts/check.sh) | Runs every example against the live site |

More detail is on the [developers page](https://tuckaway.ie/developers/).

## Good to know

Save only what you have the right to keep. Tuckaway is independent, and TikTok, Instagram and X do not run or endorse it. [What is Tuckaway?](https://tuckaway.ie/about/) tells you more.

Made by [WyrmKeep](https://github.com/WyrmKeep). Questions and problems: `wyrmkeepcontent@gmail.com`.

The code here is under the [MIT licence](LICENSE), so use it however you like. Tuck the dormouse and the Tuckaway name are not part of that licence.
