import { QRCodeSVG } from "qrcode.react";
import { Wifi, Smartphone, Plus } from "lucide-react";

/**
 * The screen you show staff so they can get the till onto their phone.
 *
 * Show this on the shop computer. Staff point their phone camera at the square,
 * tap the link that pops up, and the till opens. Nobody types an address.
 *
 * The address is read from the configured server, so it stays correct even
 * after the shop changes network and the computer gets a new address.
 */
const ConnectPage = () => {
  // The data server and the till are on the same machine, on different ports.
  let host = window.location.hostname;
  try {
    const configured =
      (import.meta.env.VITE_LOCAL_SUPABASE_URL as string | undefined) ||
      (import.meta.env.VITE_SUPABASE_URL as string | undefined);
    if (configured) host = new URL(configured).hostname;
  } catch {
    /* fall back to whatever this page was opened with */
  }
  const url = `http://${host}:8080`;
  const onLaptop = host === "localhost" || host === "127.0.0.1";

  return (
    <div className="min-h-screen bg-background flex items-center justify-center p-6">
      <div className="w-full max-w-3xl">
        <div className="text-center mb-8">
          <h1 className="text-3xl sm:text-4xl font-bold text-foreground mb-2">
            Put the till on your phone
          </h1>
          <p className="text-muted-foreground">
            Point your phone camera at the square below. No typing.
          </p>
        </div>

        <div className="grid sm:grid-cols-[auto_1fr] gap-8 items-center bg-card border border-border rounded-2xl p-6 sm:p-10">
          <div className="bg-white p-4 rounded-xl mx-auto">
            {onLaptop ? (
              <div className="w-[240px] h-[240px] flex items-center justify-center text-center text-sm text-neutral-500 p-4">
                The shop network address is not set yet. Start the server, then
                reload this page.
              </div>
            ) : (
              <QRCodeSVG value={url} size={240} level="M" />
            )}
          </div>

          <ol className="space-y-5">
            <li className="flex gap-3">
              <Wifi className="h-5 w-5 mt-0.5 shrink-0 text-muted-foreground" />
              <div>
                <p className="font-semibold text-foreground">
                  1. Join the shop WiFi
                </p>
                <p className="text-sm text-muted-foreground">
                  The same WiFi as this computer. This is the only requirement.
                </p>
              </div>
            </li>
            <li className="flex gap-3">
              <Smartphone className="h-5 w-5 mt-0.5 shrink-0 text-muted-foreground" />
              <div>
                <p className="font-semibold text-foreground">
                  2. Scan the square with your camera
                </p>
                <p className="text-sm text-muted-foreground">
                  Tap the link that appears. The till opens and you sign in as
                  usual.
                </p>
              </div>
            </li>
            <li className="flex gap-3">
              <Plus className="h-5 w-5 mt-0.5 shrink-0 text-muted-foreground" />
              <div>
                <p className="font-semibold text-foreground">
                  3. Add it to your home screen
                </p>
                <p className="text-sm text-muted-foreground">
                  Browser menu (<span className="font-mono">⋮</span>) → <span className="font-medium text-foreground">Add to Home screen</span>.
                  After this you just tap the icon. You never see an address
                  again.
                </p>
              </div>
            </li>
          </ol>
        </div>

        <div className="mt-6 text-center">
          <p className="text-xs uppercase tracking-wider text-muted-foreground mb-1">
            If you would rather type it
          </p>
          <p className="font-mono text-lg text-foreground">{url}</p>
        </div>

        <p className="mt-8 text-center text-sm text-muted-foreground max-w-xl mx-auto">
          This till keeps working when the internet goes down, because it talks
          to the computer in this shop rather than the internet. Orders are sent
          up on their own as soon as the connection returns.
        </p>
      </div>
    </div>
  );
};

export default ConnectPage;
