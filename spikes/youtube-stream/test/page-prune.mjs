// Runs page.js against a stub page and feeds its fetch hook the response shapes YouTube uses:
// a plain player response, get_watch's list, a prefetched response inside a link, and the
// Shorts sequence. Ads must go, everything else must stay, and lengths are kept by video id.
import { readFileSync } from "node:fs";
import vm from "node:vm";

const responses = {
  "https://www.youtube.com/youtubei/v1/player?prettyPrint=false": { adPlacements: [1], adSlots: [1], videoDetails: { videoId: "aaa", lengthSeconds: "234" }, streamingData: {} },
  "https://www.youtube.com/youtubei/v1/get_watch?x=1": [{ playerResponse: { adPlacements: [1], playerAds: [1], videoDetails: { videoId: "bbb", lengthSeconds: "60" } } }, { watchNextResponse: { contents: {} } }],
  "https://www.youtube.com/youtubei/v1/navigation/resolve_url": { endpoint: { watchEndpoint: { videoId: "ccc", unserializedPrefetchData: { playerResponse: { adSlots: [1], videoDetails: { videoId: "ccc", lengthSeconds: "90" } } } } } },
  "https://www.youtube.com/youtubei/v1/reel/reel_watch_sequence": { entries: [{ command: { reelWatchEndpoint: { videoId: "s1" } } }, { command: { reelWatchEndpoint: { videoId: "ad", adClientParams: { isAd: true } } } }] },
  "https://www.youtube.com/youtubei/v1/browse": { adSlots: ["not a player response, left alone"] },
};
class Doc {}
const document = Object.assign(new Doc(), {
  documentElement: { dataset: {} }, body: {}, addEventListener() {}, querySelector: () => null, querySelectorAll: () => [],
});
const window = { addEventListener() {}, fetch: async (url) => new Response(JSON.stringify(responses[url])) };
const ctx = {
  window, document, Document: Doc, console: { log() {} }, Response, JSON, WeakMap, Map,
  XMLHttpRequest: class { open() {} addEventListener() {} },
  MutationObserver: class { observe() {} },
  requestAnimationFrame() {}, location: { href: "https://www.youtube.com/watch?v=aaa" },
};
vm.createContext(ctx);
vm.runInContext(readFileSync(new URL("../../../Extensions/YouTube/Resources/page.js", import.meta.url), "utf8"), ctx);

const get = async (url) => (await window.fetch(url)).json();
const [player, watch, resolved, shorts, browse] = await Promise.all(Object.keys(responses).map(get));
const lengths = JSON.parse(document.documentElement.dataset.rinseLengths);
const checks = {
  "player: ads gone, stream kept": !player.adPlacements && !player.adSlots && !!player.streamingData,
  "get_watch list: ads gone, still a list of two": Array.isArray(watch) && watch.length === 2 && !watch[0].playerResponse.adPlacements && !watch[0].playerResponse.playerAds && !!watch[1].watchNextResponse,
  "prefetched response: ads gone": !resolved.endpoint.watchEndpoint.unserializedPrefetchData.playerResponse.adSlots,
  "Shorts: the ad entry is dropped, the video stays": shorts.entries.length === 1 && shorts.entries[0].command.reelWatchEndpoint.videoId === "s1",
  "other endpoints untouched": browse.adSlots?.length === 1,
  "lengths kept by video id": lengths.aaa === 234 && lengths.bbb === 60 && lengths.ccc === 90,
  "pruned count reported": JSON.parse(document.documentElement.dataset.rinsePage).pruned === 6,
};
const failed = Object.entries(checks).filter(([, ok]) => !ok).map(([name]) => name);
console.log(failed.length ? `FAIL: ${failed.join(", ")}` : "PASS", JSON.stringify(lengths));
process.exit(failed.length ? 1 : 0);
