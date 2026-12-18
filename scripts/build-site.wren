import "os" for Process
import "io" for Directory, File

// ---------------------------------------------------------------- pomocnicze

class Util {
  // cudzyslow powloki: 'a'\''b'
  static q(s) { "'" + s.replace("'", "'\\''") + "'" }

  // porzadek leksykograficzny po bajtach (String w Wren nie ma operatora <)
  static less(a, b) {
    var x = a.bytes
    var y = b.bytes
    var n = x.count < y.count ? x.count : y.count
    for (i in 0...n) {
      if (x[i] != y[i]) return x[i] < y[i]
    }
    return x.count < y.count
  }

  static sorted(list) {
    list.sort {|a, b| Util.less(a, b) }
    return list
  }

  // rekurencyjnie: wszystkie pliki *.hcs pod katalogiem, posortowane
  static findHcs(dir) {
    var out = []
    Util.walk_(dir, out)
    return Util.sorted(out)
  }

  static walk_(dir, out) {
    for (name in Directory.list(dir)) {
      var path = dir + "/" + name
      if (Directory.exists(path)) {
        Util.walk_(path, out)
      } else if (name.endsWith(".hcs")) {
        out.add(path)
      }
    }
  }
}

// ---------------------------------------------------------------- tryb: patch

class Patch {
  // podmienia tylko PIERWSZE wystapienie (jak replace_plain w wersji Lua)
  static run(htmlPath, script) {
    var html = File.read(htmlPath)
    var from = "src=\"app.js\""
    var parts = html.split(from)
    if (parts.count == 1) {
      System.write(html)
      return
    }
    var out = parts[0] + "src=\"" + script + "\"" + parts[1]
    for (i in 2...parts.count) out = out + from + parts[i]
    System.write(out)
  }
}

// ---------------------------------------------------------------- tryb: plan

class Plan {
  // stale czesci skryptu sh; zmienne srodowiskowe rozwiazuje powloka
  static prelude(selfPath) {
    return [
      "# wygenerowane przez scripts/build-site.wren -- nie edytowac recznie",
      "HACKERC=\"${HACKERC:-hackerc}\"",
      "OUT=\"${OUT:-_site}\"",
      "SITE_BASE=\"${SITE_BASE:-}\"",
      "WREN=\"${WREN:-wren_cli}\"",
      "SELF=" + Util.q(selfPath),
      "",
      "strip_ansi() { sed 's/\\x1b\\[[0-9;]*m//g'; }",
      "",
      "build_page() {",
      "  f=$1",
      "  rel=${f##*cmd/pages/}",
      "  base=${rel\%.hcs}",
      "  name=${base##*/}",
      "  tmp=$(mktemp -d)",
      "  echo \"==> $rel\"",
      "  if ! \"$HACKERC\" build \"$f\" -o \"$tmp\" >\"$tmp/log\" 2>&1; then",
      "    strip_ansi <\"$tmp/log\"",
      "    echo \"BLAD: $rel\" >&2",
      "    exit 1",
      "  fi",
      "  mkdir -p \"$OUT/$(dirname \"$base\")\"",
      "  script=\"$name.app.js\"",
      "  if [ -n \"$SITE_BASE\" ] && { [ \"$rel\" = 404.hcs ] || [ \"$rel\" = offline.hcs ]; }; then",
      "    script=\"$SITE_BASE$script\"",
      "  fi",
      "  \"$WREN\" \"$SELF\" patch \"$tmp/index.html\" \"$script\" >\"$OUT/$base.html\"",
      "  cp \"$tmp/app.js\" \"$OUT/$base.app.js\"",
      "  rm -rf \"$tmp\"",
      "}",
      "",
      "build_worker() {",
      "  echo \"==> $2\"",
      "  mkdir -p \"$(dirname \"$OUT/$2\")\"",
      "  if ! \"$HACKERC\" build \"$1\" -o \"$OUT/$2\" >/dev/null; then",
      "    echo \"BLAD: $1\" >&2",
      "    exit 1",
      "  fi",
      "}",
      "",
      "mkdir -p \"$OUT\""
    ]
  }

  static emit(lines) {
    for (l in lines) System.print(l)
  }

  static run(pages) {
    var selfPath = Process.allArguments.count > 1 ? Process.allArguments[1] : "scripts/build-site.wren"
    Plan.emit(Plan.prelude(selfPath))

    // wybrane strony: tylko one (bez krokow 1 i 3)
    if (pages.count > 0) {
      for (f in pages) System.print("build_page " + Util.q(f))
      return
    }

    // 1. pliki statyczne
    var excludes = ["./.git", "./.github", "./.gitignore", "./cmd", "./scripts", "./Bit.hk", "./cache"]
    System.print("echo '==> pliki statyczne'")
    System.print("EXC=''")
    for (e in excludes) System.print("EXC=\"$EXC --exclude=" + Util.q(e) + "\"")
    // OUT wzgledny lezy w katalogu repo -- nie wolno go skopiowac do samego siebie
    System.print("case \"$OUT\" in /*) ;; *) EXC=\"$EXC --exclude=./$OUT\" ;; esac")
    System.print("eval \"tar -c $EXC . | tar -x -C \\\"$OUT\\\"\"")
    System.print(": >\"$OUT/.nojekyll\"")

    // 2. strony
    for (f in Util.findHcs("cmd/pages")) System.print("build_page " + Util.q(f))

    // 3. workery
    System.print("build_worker cmd/worker/sw.hcs sw.js")
    System.print("build_worker cmd/worker/hsharp_worker.hcs h-sharp/playground/worker.js")

    System.print("count=$(find \"$OUT\" -type f | wc -l | tr -d ' ')")
    System.print("echo \"Gotowe: $OUT ($count plikow)\"")
  }
}

// ---------------------------------------------------------------- wejscie

var args = Process.arguments
if (args.count == 0) {
  System.print("Uzycie: wren_cli scripts/build-site.wren plan [strony...] | patch <index.html> <skrypt>")
  Fiber.abort("brak podkomendy")
}

var cmd = args[0]
if (cmd == "plan") {
  Plan.run(args.count > 1 ? args[1..-1] : [])
} else if (cmd == "patch") {
  if (args.count != 3) Fiber.abort("patch wymaga: <index.html> <skrypt>")
  Patch.run(args[1], args[2])
} else {
  Fiber.abort("nieznana podkomenda: " + cmd)
}
