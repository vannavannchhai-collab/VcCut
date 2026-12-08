import base64, getpass, json, urllib.request

path = "VcCut/Views/EditorView.swift"
with open(path, "r", encoding="utf-8") as f:
    text = f.read()

target = "                }\n            }\n                // Freehand Drawings Layer"
replacement = "                }\n                // Freehand Drawings Layer"

if target in text:
    text = text.replace(target, replacement, 1)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)
    print("Patched EditorView.swift!")
else:
    print("Already patched or target not found.")

token = getpass.getpass("GitHub Token: ").strip()
url = f"https://api.github.com/repos/vannavannchhai-collab/VcCut/contents/{path}"
headers = {"Authorization": f"token {token}", "Accept": "application/vnd.github.v3+json"}

req = urllib.request.Request(url + "?ref=main", headers=headers)
with urllib.request.urlopen(req) as resp:
    sha = json.loads(resp.read().decode())["sha"]

payload = json.dumps({
    "message": "Fix extraneous brace in EditorView.swift",
    "content": base64.b64encode(text.encode("utf-8")).decode("ascii"),
    "sha": sha,
    "branch": "main"
}).encode("utf-8")

put_req = urllib.request.Request(url, data=payload, headers=headers, method="PUT")
with urllib.request.urlopen(put_req) as resp:
    print("Pushed successfully! Status:", resp.status)
