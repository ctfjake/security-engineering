#!/bin/bash
# Tests for scripts/md2html.
#
# Usage: /bin/bash tests/md2html.sh
#
# Converts small Markdown inputs in a temporary folder and checks the HTML:
# escaping in every construct, the security headers, the report subset, and
# that no text is dropped. Prints one FAIL block per failing case. Exits 0
# when every case passes, 1 when any fails.

set -u
LC_ALL=C
export LC_ALL
HERE=$(cd "$(dirname "$0")" && pwd -P)
M2H=$(cd "$HERE/.." && pwd -P)/scripts/md2html
TMP=$(mktemp -d "${TMPDIR:-/tmp}/md2html-tests.XXXXXX") || exit 2
trap 'rm -rf "$TMP"' EXIT
NL='
'
NCASE=0
NFAIL=0

start() { CASE=$1; REASONS=; NCASE=$((NCASE + 1)); IN=$TMP/in$NCASE.md; HTML=$TMP/out$NCASE.html; }
convert() { OUT=$(/bin/bash "$M2H" "$IN" "$HTML" 2>&1 < /dev/null); RC=$?; }
finish() {
  if [ -n "$REASONS" ]; then NFAIL=$((NFAIL + 1)); printf 'FAIL: %s\n%s' "$CASE" "$REASONS"; fi
}
bad() { REASONS="$REASONS    $1$NL"; }
rc() { [ "$RC" = "$1" ] || bad "exit code $RC, wanted $1"; }
html_has() { grep -qF -- "$1" "$HTML" 2> /dev/null || bad "html lacks: $1"; }
html_lacks() { if grep -qiF -- "$1" "$HTML" 2> /dev/null; then bad "html has: $1"; fi; }
# Escaped content may say "src=" as text, so attributes are checked inside real tags.
no_active_content() {
  for s in "<script" "<link" "<base" "<img" "<iframe" "<object" "<embed" "<svg" "<form" "url(" "@import"; do html_lacks "$s"; done
  if grep -qiE '<[a-z][^>]*[[:space:]](src|href|action|on[a-z]+)=' "$HTML"; then bad "html has a src, href, action or event attribute"; fi
}

REPORT='---
mode: review
topic: escaping
verdict: CHANGES NEEDED
injection: yes
counts: 1 Critical, 1 High, 0 Medium, 2 Low
tone: high
about: Change review · lantern · base origin/main @ 3f2a9c1 · /security 0.1.0 · 2026-12-19
---

# Change review: <b>escaping</b>

**Warning:** something tried to instruct AI assistants.

## At a glance

Plain <script>alert("p")</script> & '"'"'quote'"'"' text with **bold <i>x</i>** and `<code> **not bold**`.
A second line of the same paragraph.

## What you need to do

1. Fix <script>alert(1)</script>. Done when: `test <x>` passes.
2. Second action. Done when: done.

## Findings

### F1. Title <script>alert(2)</script>

What it is, in plain words <u>here</u>.

Rating: Impact 3 × Likelihood 2 = 6 (High)
Reason: Impact 3 because <x>; Likelihood 2 because y.
Where: api/x.ts:3 <svg onload=alert(3)>
Evidence: line cited, not run

## Checked and cleared

| Area | Control |
|---|---|
| <img src=x onerror=alert(4)> | `<script>` |

- Not read: none.
- Missing: who may call <it>.

```sh fenceinfo <b>word</b>
<script>alert(5)</script> & raw
  indented line
``` closingtrail words

Odd line with a lone ` backtick <b>.

---

**Talk to the security team before merging.** "<msg>"

Advice, not sign-off.'

start "-h prints the usage and exits 0"
OUT=$(/bin/bash "$M2H" -h 2>&1)
RC=$?
rc 0
case $OUT in *"Usage: md2html <in.md> <out.html>"*) ;; *) bad "no usage line" ;; esac
finish

start "a wrong number of arguments exits 2"
OUT=$(/bin/bash "$M2H" only-one 2>&1)
RC=$?
rc 2
finish

start "a missing input file exits 2"
OUT=$(/bin/bash "$M2H" "$TMP/nope.md" "$TMP/nope.html" 2>&1)
RC=$?
rc 2
[ ! -e "$TMP/nope.html" ] || bad "wrote output"
finish

start "the page has the CSP meta right after charset, and no script, link or outside resource"
printf '%s\n' "$REPORT" > "$IN"
convert
rc 0
[ "$(sed -n 5p "$HTML")" = "<meta http-equiv=\"Content-Security-Policy\" content=\"default-src 'none'; style-src 'unsafe-inline'\">" ] || bad "line 5 is not the CSP meta: $(sed -n 5p "$HTML")"
[ "$(sed -n 4p "$HTML")" = '<meta charset="utf-8">' ] || bad "line 4 is not the charset meta"
no_active_content
finish

start "<script> and other markup are escaped in every construct"
printf '%s\n' "$REPORT" > "$IN"
convert
html_has "<title>Change review: &lt;b&gt;escaping&lt;/b&gt;</title>"
html_has "<h1>Change review: &lt;b&gt;escaping&lt;/b&gt;</h1>"
html_has "Plain &lt;script&gt;alert(&quot;p&quot;)&lt;/script&gt; &amp; &#39;quote&#39; text"
html_has "<strong>bold &lt;i&gt;x&lt;/i&gt;</strong>"
html_has "<code>&lt;code&gt; **not bold**</code>"
html_has "Fix &lt;script&gt;alert(1)&lt;/script&gt;."
html_has '<span class="done">Done when: <code>test &lt;x&gt;</code> passes.</span>'
html_has "Title &lt;script&gt;alert(2)&lt;/script&gt;</h3>"
html_has "<dd>api/x.ts:3 &lt;svg onload=alert(3)&gt;</dd>"
html_has "<td>&lt;img src=x onerror=alert(4)&gt;</td><td><code>&lt;script&gt;</code></td>"
html_has "&lt;script&gt;alert(5)&lt;/script&gt; &amp; raw"
html_has "Odd line with a lone \` backtick &lt;b&gt;."
html_has "&quot;&lt;msg&gt;&quot;"
html_lacks "<script"
html_lacks "<svg"
html_lacks "<img"
html_lacks "<u>"
html_lacks "<i>"
finish

start "front matter becomes the verdict banner with pills for non-zero counts"
printf '%s\n' "$REPORT" > "$IN"
convert
html_has '<div class="verdict tone-high"><b>CHANGES NEEDED</b><span class="pill pill-crit">1 Critical</span><span class="pill pill-high">1 High</span><span class="pill pill-low">2 Low</span></div>'
html_has '<p class="meta">Change review · lantern · base origin/main @ 3f2a9c1 · /security 0.1.0 · 2026-12-19</p>'
html_lacks "0 Medium"
finish

start "a finding becomes a card with its severity pill, rating box, reason and fields"
printf '%s\n' "$REPORT" > "$IN"
convert
html_has '<article class="finding sev-high">'
html_has '<h3><span class="pill pill-high">High</span><span class="fid">F1</span> Title'
html_has '<div class="rating">Rating: Impact 3 × Likelihood 2 = 6 (High)</div>'
html_has '<p class="reason">Reason: Impact 3 because &lt;x&gt;; Likelihood 2 because y.</p>'
html_has '<dt>Evidence</dt><dd>line cited, not run</dd>'
finish

start "lists, tables, code blocks, the warning and the footer use the report styles"
printf '%s\n' "$REPORT" > "$IN"
convert
html_has '<p class="warn"><strong>Warning:</strong> something tried to instruct AI assistants.</p>'
html_has '<li class="notread">Not read: none.'
html_has '<li class="missing">Missing: who may call &lt;it&gt;.'
html_has '<thead><tr><th>Area</th><th>Control</th></tr></thead><tbody>'
html_has '<pre><code>&lt;script&gt;alert(5)&lt;/script&gt; &amp; raw'
html_has '  indented line</code></pre>'
html_has '<p class="codelabel">sh fenceinfo &lt;b&gt;word&lt;/b&gt;</p>'
html_has '<p class="codelabel">closingtrail words</p>'
html_has '<footer class="foot">'
html_has '<p><strong>Talk to the security team before merging.</strong> &quot;&lt;msg&gt;&quot;</p>'
finish

start "no word of the input is dropped from the page"
printf '%s\n' "$REPORT" > "$IN"
convert
TEXT=$(sed -e 's/<[^>]*>/ /g' -e 's/&lt;/</g' -e 's/&gt;/>/g' -e 's/&quot;/"/g' -e "s/&#39;/'/g" -e 's/&amp;/\&/g' "$HTML")
for w in $(printf '%s\n' "$REPORT" | sed -e '1,/^---$/d' | tr -c 'A-Za-z0-9' ' '); do
  case $TEXT in *"$w"*) ;; *) bad "dropped word: $w" ;; esac
done
finish

start "an ordered list that starts at 3 keeps its number"
printf '## Steps\n\n3. Third.\n4. Fourth.\n' > "$IN"
convert
html_has '<ol start="3">'
finish

start "a document with no front matter still converts, with no banner"
printf '# Title\n\nJust text.\n' > "$IN"
convert
rc 0
html_has "<h1>Title</h1>"
html_lacks 'class="verdict'
finish

start "an unclosed front matter block is shown as text, not hidden"
printf -- '---\nmode: review\n\n## At a glance\n\nVisible words.\n' > "$IN"
convert
rc 0
html_has "Visible words."
html_has "mode: review"
finish

start "an unknown tone or label in front matter falls back to a neutral style"
printf -- '---\nverdict: <x>\ntone: evil" onmouseover="x\ncounts: 1 Evil, 1 High\n---\n\n# T\n' > "$IN"
convert
rc 0
html_has '<div class="verdict tone-none"><b>&lt;x&gt;</b><span class="pill pill-high">1 High</span></div>'
html_lacks "onmouseover"
html_lacks "Evil"
finish

start "md2html refuses to write through a symbolic link"
printf '# T\n' > "$IN"
ln -s "$TMP/target$NCASE" "$HTML"
convert
rc 2
[ ! -e "$TMP/target$NCASE" ] || bad "wrote through the link"
finish

# ---------------------------------------------------------------- Mermaid diagrams

CSP_PLAIN="<meta http-equiv=\"Content-Security-Policy\" content=\"default-src 'none'; style-src 'unsafe-inline'\">"
VENDOR=$(cd "$HERE/.." && pwd -P)/lib/vendor/mermaid.min.js
FENCE='```'
diagram() { printf '# T\n\n## Data flow\n\n%smermaid\n%s\n%s\n' "$FENCE" "$1" "$FENCE"; }

# split_scripts: write the text of each inline <script> in $HTML to
# $TMP/s$NCASE/1, 2, ... exactly as the browser hashes it. Line by line,
# because the library holds every byte value awk could use as a separator.
split_scripts() {
  rm -rf "$TMP/s$NCASE"; mkdir "$TMP/s$NCASE"
  awk -v d="$TMP/s$NCASE" '{
    s = $0
    while (s != "") {
      if (!in_script) {
        p = index(s, "<script>"); if (p == 0) break
        f = d "/" (++n); in_script = 1; s = substr(s, p + 8); continue
      }
      q = index(s, "</script>")
      if (q == 0) { printf "%s\n", s > f; break }
      printf "%s", substr(s, 1, q - 1) > f; close(f); in_script = 0; s = substr(s, q + 9)
    }
    if (in_script && s == "") printf "\n" > f
  }' "$HTML"
}
b64sha() { openssl dgst -sha256 -binary "$1" | openssl base64 -A; }
# The page with its two script elements removed, for the active-content checks.
without_scripts() {
  awk '{ s = $0; t = ""
    while (s != "") {
      if (!in_script) { p = index(s, "<script>"); if (p == 0) { t = t s; break }; t = t substr(s, 1, p - 1); s = substr(s, p + 8); in_script = 1; continue }
      q = index(s, "</script>"); if (q == 0) break
      s = substr(s, q + 9); in_script = 0
    }
    print t }' "$HTML" > "$HTML.text"
}

# drawn: the page draws the diagram with exactly two scripts, the vendored
# library and md2html's start-up script, and its CSP allows exactly their
# hashes, recomputed here from the page itself.
drawn() {
  rc 0
  csp=$(sed -n 5p "$HTML")
  case $csp in
    "<meta http-equiv=\"Content-Security-Policy\" content=\"default-src 'none'; style-src 'unsafe-inline'; script-src 'sha256-"*"' 'sha256-"*"'\">") ;;
    *) bad "line 5 is not the CSP with two script hashes: $csp" ;;
  esac
  case $csp in *unsafe-eval* | *"script-src 'unsafe-inline'"* | *"'unsafe-hashes'"* | *strict-dynamic*) bad "the CSP loosens script-src: $csp" ;; esac
  [ "$(grep -o '<script' "$HTML" | wc -l | tr -d ' ')" = 2 ] || bad "the page does not have exactly two <script tags"
  [ "$(grep -o '<script>' "$HTML" | wc -l | tr -d ' ')" = 2 ] || bad "a <script tag has attributes"
  split_scripts
  want=$(printf '%s\n' "$csp" | sed -e "s/.*script-src //" -e 's/">$//' | tr ' ' '\n' | sort)
  got=$(for f in "$TMP/s$NCASE"/*; do printf "'sha256-%s'\n" "$(b64sha "$f")"; done | sort)
  [ "$want" = "$got" ] || bad "the CSP hashes ($want) are not the hashes of the page's scripts ($got)"
  cmp -s "$TMP/s$NCASE/1" "$VENDOR" || bad "the first script is not lib/vendor/mermaid.min.js byte for byte"
  grep -qF "securityLevel: 'strict'" "$TMP/s$NCASE/2" || bad "the start-up script does not set securityLevel strict"
  first_script=$(grep -n '<script>' "$HTML" | head -1 | cut -d: -f1)
  main_end=$(grep -n '</main>' "$HTML" | head -1 | cut -d: -f1)
  [ "${first_script:-0}" -gt "${main_end:-0}" ] || bad "the scripts do not come after the end of the report"
  without_scripts
  HTML_SAVED=$HTML; HTML=$HTML.text; no_active_content; HTML=$HTML_SAVED
}

# shown_as_text: the block is a plain, escaped code block with a note, and
# the page is exactly as script-free as a report with no diagram.
shown_as_text() {
  rc 0
  [ "$(sed -n 5p "$HTML")" = "$CSP_PLAIN" ] || bad "line 5 is not the script-free CSP: $(sed -n 5p "$HTML")"
  html_lacks 'class="mermaid"'
  html_has '<p class="codelabel">Diagram shown as text: '
  html_has '<pre><code>'
  no_active_content
}

start "the vendored Mermaid library is present and safe to inline"
[ -f "$VENDOR" ] || bad "lib/vendor/mermaid.min.js is missing"
if grep -qiE '</?script' "$VENDOR"; then bad "lib/vendor/mermaid.min.js contains <script or </script"; fi
finish

start "a report whose code blocks are not mermaid stays script-free"
printf '# T\n\n## Data flow\n\n%ssh\necho mermaid\n%s\n\n%smermaid extra\nflowchart LR\n  a --> b\n%s\n' "$FENCE" "$FENCE" "$FENCE" "$FENCE" > "$IN"
convert
rc 0
[ "$(sed -n 5p "$HTML")" = "$CSP_PLAIN" ] || bad "line 5 is not the script-free CSP"
html_lacks 'class="mermaid"'
html_has '<p class="codelabel">mermaid extra</p>'
no_active_content
finish

start "a flowchart is drawn, with its source escaped and readable without scripts"
diagram 'flowchart LR
  user([Browser user]) -->|chat text & "notes"| api[API]
  subgraph cloud [Trust boundary: app to vendor]
    api ==> llm[Model API]
  end' > "$IN"
convert
drawn
html_has '<pre class="mermaid">flowchart LR'
html_has '--&gt;|chat text &amp; &quot;notes&quot;| api[API]'
html_has '    api ==&gt; llm[Model API]'
html_has '  end</pre>'
finish

start "a sequence diagram and a state diagram are drawn"
{ diagram 'sequenceDiagram
  Browser->>API: chat text'; printf '\n'; diagram 'stateDiagram-v2
  [*] --> Draft'; } > "$IN"
convert
drawn
html_has '<pre class="mermaid">sequenceDiagram'
html_has '<pre class="mermaid">stateDiagram-v2'
finish

# Each case: a name, the diagram, and an escaped piece of it that must show.
while IFS='|' read -r name body piece; do
  start "a diagram with $name is shown as text"
  diagram "$(printf '%b' "$body")" > "$IN"
  convert
  shown_as_text
  html_has "$piece"
  finish
done << 'CASES'
an init directive|flowchart LR\n  %%{init: {"securityLevel": "loose"}}%%\n  a --> b|%%{init: {&quot;securityLevel&quot;: &quot;loose&quot;}}%%
front matter settings|---\nconfig:\n  securityLevel: loose\n---\nflowchart LR\n  a --> b|  securityLevel: loose
a click callback|flowchart LR\n  a --> b\n  click a call alert(1)|  click a call alert(1)
an upper-case click link|flowchart LR\n  a --> b\n  CLICK a HREF "https://example.com"|  CLICK a HREF &quot;https://example.com&quot;
a call after a semicolon|flowchart LR\n  a --> b; call fn()|a --&gt; b; call fn()
a script tag|flowchart LR\n  a["<script>alert(1)</script>"] --> b|a[&quot;&lt;script&gt;alert(1)&lt;/script&gt;&quot;]
a pre-closing script tag|flowchart LR\n  a --> b</pre><script>alert(1)</script>|a --&gt; b&lt;/pre&gt;&lt;script&gt;alert(1)&lt;/script&gt;
a javascript: URL|flowchart LR\n  a["JavaScript:alert(1)"] --> b|a[&quot;JavaScript:alert(1)&quot;]
a Mermaid character code|flowchart LR\n  a["#60;img src=x onerror=alert(1)#62;"] --> b|#60;img src=x onerror=alert(1)#62;
an HTML character code|flowchart LR\n  a["&lt;b&gt;bold&lt;/b&gt;"] --> b|a[&quot;&amp;lt;b&amp;gt;bold&amp;lt;/b&amp;gt;&quot;]
an image shape|flowchart LR\n  a@{ img: "https://example.com/x.png" } --> b|a@{ img: &quot;https://example.com/x.png&quot; }
a sequence link menu|sequenceDiagram\n  link API: Docs @ https://example.com\n  Browser->>API: hi|  link API: Docs @ https://example.com
a classDef style|flowchart LR\n  a --> b\n  classDef hide fill:#fff,color:#fff|  classDef hide fill:#fff,color:#fff
a style line|stateDiagram-v2\n  [*] --> a\n  style a fill:#fff|  style a fill:#fff
an unsupported type|pie title Spend\n  "a" : 1|pie title Spend
a look-alike type|flowchart-elk LR\n  a --> b|flowchart-elk LR
nothing in it|\n|<pre><code></code></pre>
CASES

start "an unclosed mermaid block is shown as text"
printf '# T\n\n%smermaid\nflowchart LR\n  a --> b\n' "$FENCE" > "$IN"
convert
shown_as_text
html_has 'the code block is never closed'
finish

start "the reason a diagram is shown as text names its line"
diagram 'flowchart LR
  a --> b
  click a call alert(1)' > "$IN"
convert
html_has '<p class="codelabel">Diagram shown as text: line 3 has click or href.</p>'
finish

start "one drawn and one refused diagram: scripts for the drawn one, text for the other"
{ diagram 'flowchart LR
  a --> b'; printf '\n'; diagram 'flowchart LR
  click a href "javascript:alert(1)"'; } > "$IN"
convert
drawn
[ "$(grep -c '<pre class="mermaid">' "$HTML")" = 1 ] || bad "wanted exactly one drawn diagram"
html_has '<p class="codelabel">Diagram shown as text: line 2 has a javascript: link.</p>'
finish

# A copy of md2html in a tree whose library is missing or unsafe.
FAKE=$TMP/fake
mkdir -p "$FAKE/scripts" "$FAKE/lib/vendor"
cp "$M2H" "$FAKE/scripts/md2html"

start "without the vendored library a diagram is shown as text"
diagram 'flowchart LR
  a --> b' > "$IN"
OUT=$(/bin/bash "$FAKE/scripts/md2html" "$IN" "$HTML" 2>&1); RC=$?
shown_as_text
html_has 'the diagram library is missing or damaged'
finish

start "a library that could close its <script> element is never inlined"
printf 'var a = "</SCRIPT><img src=x onerror=alert(1)>";\n' > "$FAKE/lib/vendor/mermaid.min.js"
diagram 'flowchart LR
  a --> b' > "$IN"
OUT=$(/bin/bash "$FAKE/scripts/md2html" "$IN" "$HTML" 2>&1); RC=$?
shown_as_text
html_lacks 'onerror'
finish

echo "md2html tests: $((NCASE - NFAIL)) of $NCASE passed"
[ "$NFAIL" -eq 0 ]
