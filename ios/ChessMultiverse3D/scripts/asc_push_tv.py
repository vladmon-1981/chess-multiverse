#!/usr/bin/env python3
"""Страница Apple TV в черновике версии tvOS (01.12.2026).

  python3 ios/ChessMultiverse3D/scripts/asc_push_tv.py 1.2.0 [build] [texts] [notes] [shots]   # без шагов — все

  build  — привязать последнюю VALID-сборку tvOS этой версии
  texts  — описание и промотекст из AppStore/tv_texts.py во все локали версии
  notes  — заметка для проверяющих (tv_texts.NOTES)
  shots  — кадры 1920×1080 из AppStore/screenshots-tvos/<ru|en>/*.png в набор APP_APPLE_TV
           (ru и uk — русские кадры, остальные — английские); старые кадры набора удаляются
На проверку НЕ отправляет.
"""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import asc_tv_profile as a  # noqa: E402
from asc_push_aso import put_asset, get_set, call  # noqa: E402
AS = os.path.join(os.path.dirname(HERE), "AppStore")
sys.path.insert(0, AS)
import tv_texts as T  # noqa: E402

APP = "6828224064"


def main():
    ver, steps = sys.argv[1], sys.argv[2:] or ["build", "texts", "notes", "shots"]
    os.chdir(os.path.dirname(HERE))  # asc.env: путь к ключу относительный
    tok = a.token(a.load_env())
    v = call(tok, "GET", f"/v1/apps/{APP}/appStoreVersions", {"filter[platform]": "TV_OS", "filter[versionString]": ver})["data"][0]
    vid = v["id"]; print("версия", ver, v["attributes"]["appStoreState"])
    if "build" in steps:
        bs = call(tok, "GET", "/v1/builds", {"filter[app]": APP, "filter[preReleaseVersion.platform]": "TV_OS",
                  "filter[preReleaseVersion.version]": ver, "filter[processingState]": "VALID", "sort": "-uploadedDate", "limit": 1})["data"]
        b = bs[0]; call(tok, "PATCH", f"/v1/appStoreVersions/{vid}/relationships/build", body={"data": {"type": "builds", "id": b["id"]}})
        print("сборка", b["attributes"]["version"])
    locs = call(tok, "GET", f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations", {"limit": 50})["data"]
    if "texts" in steps:
        for l in locs:
            loc = l["attributes"]["locale"]
            if loc not in T.DESC: print("нет текста", loc); continue
            call(tok, "PATCH", f"/v1/appStoreVersionLocalizations/{l['id']}", body={"data": {"type": "appStoreVersionLocalizations",
                 "id": l["id"], "attributes": {"description": T.DESC[loc], "promotionalText": T.PROMO[loc]}}})
            print(loc, "тексты")
    if "notes" in steps:
        rd = call(tok, "GET", f"/v1/appStoreVersions/{vid}/appStoreReviewDetail")["data"]
        call(tok, "PATCH", f"/v1/appStoreReviewDetails/{rd['id']}", body={"data": {"type": "appStoreReviewDetails", "id": rd["id"],
             "attributes": {"notes": T.NOTES}}})
        print("заметка")
    if "shots" in steps:
        for l in locs:
            loc = l["attributes"]["locale"]
            d = os.path.join(AS, "screenshots-tvos", "ru" if loc in ("ru", "uk") else "en")
            files = sorted(f for f in os.listdir(d) if f.endswith(".png"))
            s = get_set(tok, l["id"], "appScreenshotSets", "screenshotDisplayType", "APP_APPLE_TV")
            for old in call(tok, "GET", f"/v1/appScreenshotSets/{s['id']}/appScreenshots")["data"]:
                call(tok, "DELETE", f"/v1/appScreenshots/{old['id']}")
            print(loc, "кадры:", len(files))
            for f in files:
                put_asset(tok, "appScreenshots", s["id"], os.path.join(d, f))


if __name__ == "__main__":
    main()
