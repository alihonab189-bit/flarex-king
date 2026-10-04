import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from "@/components/ui/card";
import { Separator } from "@/components/ui/separator";

const APK_PATH = "/FLAREX-KING-v3.2.0.apk";

const facts = [
  { label: "Version", value: "3.2.0 (build 25)" },
  { label: "Package", value: "com.reelzo.reelzo" },
  { label: "Size", value: "48.2 MB" },
  { label: "Backend", value: "REAL Firebase cloud" },
];

const steps = [
  {
    title: "Download",
    body: "Tap the Download button above. On Android the APK (48 MB) saves to your Downloads folder. Wi-Fi recommended.",
  },
  {
    title: "Allow install",
    body: "When Android warns about unknown apps, choose Settings → Allow from this source. This appears because the app ships outside the Play Store.",
  },
  {
    title: "Install over the old app",
    body: "Open the downloaded APK and tap Install. It installs in place over any previous FLAREX build — the signing certificate is unchanged, so your account, chats and settings stay intact.",
  },
];

export default function Home() {
  return (
    <div className="min-h-screen flex flex-col bg-[#0b0b0d] text-zinc-100">
      <main className="flex-1 w-full max-w-3xl mx-auto px-4 py-10 sm:py-16">
        <header className="text-center space-y-3">
          <Badge className="bg-amber-500/15 text-amber-400 border border-amber-500/30 hover:bg-amber-500/20">
            Official Release
          </Badge>
          <h1 className="text-4xl sm:text-5xl font-extrabold tracking-tight bg-gradient-to-r from-amber-300 via-orange-400 to-amber-500 bg-clip-text text-transparent">
            FLAREX KING
          </h1>
          <p className="text-zinc-400 text-sm sm:text-base">
            v3.2.0 — Everything real: live video streaming, walkie-talkie audio rooms, network marketplace/events, honest analytics. Every account, post, reel,
            story, chat and follow now syncs live across all devices.
          </p>
        </header>

        <Card className="mt-8 border-zinc-800 bg-zinc-900/60 backdrop-blur">
          <CardHeader className="text-center">
            <CardTitle className="text-lg sm:text-xl text-zinc-100">
              FLAREX-KING-v3.2.0.apk
            </CardTitle>
            <CardDescription>
              Same certificate since v2.2.0 — installs directly over any older
              version without losing data. Your old local account migrates
              automatically on first launch.
            </CardDescription>
          </CardHeader>
          <CardContent className="space-y-6">
            <div className="flex justify-center">
              <Button
                asChild
                size="lg"
                className="w-full sm:w-auto h-14 px-10 text-base font-semibold bg-gradient-to-r from-amber-500 to-orange-600 hover:from-amber-400 hover:to-orange-500 text-black shadow-lg shadow-orange-950/50"
              >
                <a href={APK_PATH} download>
                  ⬇ Download APK (48.2 MB)
                </a>
              </Button>
            </div>

            <Separator className="bg-zinc-800" />

            <dl className="grid grid-cols-2 gap-4 text-sm">
              {facts.map((f) => (
                <div
                  key={f.label}
                  className="rounded-lg border border-zinc-800 bg-zinc-950/60 p-3"
                >
                  <dt className="text-zinc-500 text-xs uppercase tracking-wide">
                    {f.label}
                  </dt>
                  <dd className="mt-1 font-medium text-zinc-200 break-words">
                    {f.value}
                  </dd>
                </div>
              ))}
            </dl>
          </CardContent>
        </Card>

        <section className="mt-8 space-y-4">
          <h2 className="text-lg font-semibold text-zinc-200">
            How to install
          </h2>
          <ol className="space-y-3">
            {steps.map((s, i) => (
              <li key={s.title}>
                <Card className="border-zinc-800 bg-zinc-900/40">
                  <CardContent className="flex gap-4 items-start p-4">
                    <span className="shrink-0 flex h-8 w-8 items-center justify-center rounded-full bg-amber-500/15 border border-amber-500/30 text-amber-400 font-bold text-sm">
                      {i + 1}
                    </span>
                    <div>
                      <p className="font-medium text-zinc-100">{s.title}</p>
                      <p className="mt-1 text-sm text-zinc-400 leading-relaxed">
                        {s.body}
                      </p>
                    </div>
                  </CardContent>
                </Card>
              </li>
            ))}
          </ol>
        </section>

        <p className="mt-8 text-center text-xs text-zinc-600">
          If the download stops midway, your phone storage may be full — free
          at least 300 MB and try again.
        </p>      </main>

      <footer className="mt-auto border-t border-zinc-900 py-4 text-center text-xs text-zinc-600">
        FLAREX KING · v3.2.0 (25) · com.reelzo.reelzo
      </footer>
    </div>
  );
}
