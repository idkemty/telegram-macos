"""What the app is asked to do. The steps are the options of a window in Loom's Devkit/desktop/README.md.

steps                 passed on as they are
moving                a picture in the middle of an animation: without the two waits that look.py adds at the end
first                 also takes a picture after this many of them, with the old pages
environment           TG_OFFLINE_SEED_... of the made-up account
media                 files for the folder of --sample: name there, place in the repository
words, controls       texts and ids that go into the summary
only_for_this_check   file: states: data that the made-up account lacks, the same before and after;
                      without_host opens a page alone that otherwise needs the page before it,
                      without_caller one that only opens with a state which --open can't give
"""
import json
from pathlib import Path

LONG = ("A channel about the daily work in the lab. " * 8)[:300]
FRIEND, GROUP, MESSAGE_LAB = "7770002", "4302737396", "4302737596"
STICKER = {"sticker.tgs": "Resources/tgs/birthday_cake.tgs"}
SETTINGS, BUSINESS = "packages/SettingsUI/Sources/SettingsUI/Loom/", "packages/BusinessUI/Sources/BusinessUI/Loom/"
MODERATION, VISIBILITY = "packages/PeerModerationUI/Sources/PeerModerationUI/Loom/", "packages/ChannelSettingsUI/Sources/ChannelSettingsUI/Loom/"
CHATS = "packages/ChatListUI/Sources/ChatListUI/Loom/"
VALUES = "packages/InputDataUI/Sources/InputDataUI/Loom/"


def steps(text):
    return text.split()


def tap(*names, wait=1):
    return [part for name in names for part in ("--tap", name, "--wait", str(wait))]


def opened(screen, *more):
    return [*steps(f"--open {screen} --wait 6"), *more]


def pack_emoji(number):
    return tap("k3.tap.entertainments", "pack_8800002", f"a.set_8800002.8_{number}", wait=3)


def session(number, device, platform, app, **more):
    return {"id": number, "current": False, "deviceModel": device, "platform": platform, "systemVersion": "15.1", "appName": app, "appVersion": "11.2",
            "ip": "1.2.3.4", "country": "Dubai, UAE", "activityDate": 1765801804, "passwordPending": False} | more


HERE = session("1", "Lab computer", "Linux", "Telegram", current=True)
UNFINISHED = session("3", "Chrome", "Windows", "Telegram Web", passwordPending=True)


def sessions(*all_of_them):
    return {SETTINGS + "settings.sessions.loom": {"data": {"loading": False, "sessions": list(all_of_them), "deviceModel": None, "ttlDays": 180, "monochrome": False}}}


ZONES = [{"id": "Europe/London", "title": "London", "offset": 0}, {"id": "Asia/Tashkent", "title": "Tashkent", "offset": 18000}, {"id": "Asia/Kathmandu", "title": "Kathmandu", "offset": 20700}]
WEEK = {"ready": True, "enabled": True, "timezone": "Europe/London", "days": [{"open": True, "hours": []}] * 7, "saved": None}
COUNTRIES = [{"title": title, "words": [title.lower()]} for title in ("Austria", "Belgium", "Canada", "Denmark", "Finland", "France", "Germany", "Greece", "Ireland", "Italy", "Japan", "Norway")]
AWAY = {"enabled": True, "shortcutId": "away", "recipientMode": "all", "include": [], "exclude": [], "schedule": "custom", "start": 1798880400, "end": 1799485200, "offline": True, "period": 7}
PAID_GROUP = {"ready": True, "kind": "channel", "isForum": False, "isPublic": False, "defaultFlags": 1, "maxStars": 10000, "commissionPermille": 850, "gigagroup": False, "isCreator": True,
              "memberCount": 100, "maxSupergroupMembers": 200000, "paidMessagesAvailable": True, "price": 1200, "slowMode": 10, "boosters": 3, "kickedCount": 0, "exceptions": []}
LINKED_GROUP = {"ready": True, "kind": "supergroup", "addressName": "loom_chat", "prefix": "https://t.me/", "displayPrefix": "t.me/", "isNew": False, "link": {"url": "https://t.me/+sample", "joined": 2},
                "joined": [], "canOpenLink": True, "admined": [], "adminedCount": 0, "isPremium": False, "premiumIsBlocked": False, "freeLimit": 10, "premiumLimit": 20, "usernames": [],
                "discussion": True, "joinToSend": True, "requestToJoin": True, "copyProtected": False}
# The pages of the assistant that ask before they lose what was typed: opened with data, changed, and left by the button in the corner.
ASSISTANT = "packages/AIAssistantUI/Sources/AIAssistantUI/Loom/"
AGENT = {"agentId": 7, "name": "Researcher", "instructions": "Find sources and summarise them."}
ASKING = {
    "ai.agent.basic": ("name", "modal.left", AGENT),
    "ai.agent.edit": ("name", "navigation.back", AGENT | {"without_caller": True, "initial": {"emoji": "\U0001F50E", "palette": 3, "shape": 1}, "choices": ["\U0001F50E", "\U0001F4DA", "\U0001F4DD"]}),
    "ai.agent.instructions": ("instructions", "navigation.back", AGENT),
    "ai.group.create": ("name", "modal.left", {"maximum": 3, "agentList": None, "agents": [{"id": 1, "name": "Writer"}, {"id": 2, "name": "Researcher"}]}),
    "ai.routine": ("title", "modal.left", {"without_caller": True, "modal": True, "routine": {"kind": "schedule", "id": 1, "title": "Morning news"}, "name": "Morning news",
                                            "instructions": "Summarise unread channels.", "everyMinutes": 1440, "nextRun": 1798880400}),
    "ai.shortcut.edit": ("title", "modal.left", {"original": {"id": "news", "title": "News", "json": "", "pinned": True, "icon": "\U0001F4F0"}, "name": "News", "icon": "\U0001F4F0",
                                                  "script": "ask: Summarise this week"}),
}
CHANNEL_STEPS = [*opened("channel.create"), *tap("name"), "--type", "Lab News", "--wait", "1", *tap("about"), "--type", LONG, "--wait", "2"]

SCENARIOS = {
    # text-over-its-limit-stays
    "channel-over-limit": {
        "steps": [*CHANNEL_STEPS, *tap("navigation.action.done", wait=2)], "first": len(CHANNEL_STEPS),
        "words": ["New Channel"], "controls": ["navigation.action.done"],
    },
    "channel-over-limit-shakes": {
        "steps": [*CHANNEL_STEPS, *tap("navigation.action.done", wait=0.1)], "moving": True,
        "words": ["New Channel"], "controls": ["navigation.action.done", "about"],
    },
    "bot-name-over-limit": {
        "steps": [*opened("compose.createbot"), *tap("bot_name"), "--type", "The bot of the lab " * 3 + "The bot of us", "--wait", "3"],
        "only_for_this_check": {CHATS + "compose.createbot.loom": {"without_host": True, "managerId": FRIEND, "botUsername": "lab_samplebot", "usernameCheck": {"username": "lab_samplebot", "status": "valid"}}},
        "words": ["Create"], "controls": ["modal.accept"],
    },
    # switched-off-and-on-keeps-what-was-set
    "charge-for-messages": {
        "steps": [*opened("settings.privacy.messages"), *tap("everyone", "charge")], "first": 4,
        "only_for_this_check": {SETTINGS + "settings.privacy.messages.loom": {"without_host": True, "initial": {"selection": {"mode": "paid", "price": 250, "nanos": 0}, "exceptionCounts": []}, "premium": True, "paidAvailable": True, "priceCap": 10000}},
    },
    "away-schedule": {
        "steps": [*opened("business.message"), *tap("schedule_always", "schedule_custom")], "first": 4, "size": "1000x1300",
        "only_for_this_check": {BUSINESS + "business.message.loom": {"kind": "away", "draft": AWAY, "data": {
            "saved": {"shortcutId": "away", "exclude": True, "ids": [], "schedule": "custom", "start": AWAY["start"], "end": AWAY["end"], "offline": True},
            "shortcut": {"id": "away", "avatar": "", "title": "Away message", "preview": {"text": "I'm away", "marks": []}, "count": 1}}}},
    },
    "group-price-and-boosts": {
        "steps": [*opened("peer.permissions", "--peer", GROUP), *tap("chargeStars", "chargeStars", "restrictBoosters", "restrictBoosters")], "first": 6, "size": "1000x1700",
        "only_for_this_check": {MODERATION + "peer.permissions.loom": {"chat": PAID_GROUP, "data": PAID_GROUP, "seeded": True, "price": 1200, "boosters": 3}},
    },
    "group-approval": {
        "steps": [*opened("channel.visibility"), *tap("everyone", "members", wait=4)], "first": 4, "size": "1000x1300",
        "only_for_this_check": {VISIBILITY + "channel.visibility.loom": {"isChannel": False, "data": LINKED_GROUP}},
    },
    # sessions-page-without-empty-parts
    "sessions-unfinished": {"steps": opened("settings.sessions"), "size": "1000x1100", "only_for_this_check": sessions(HERE, UNFINISHED), "words": ["Terminate all other sessions", "ACTIVE SESSIONS", "Active Sessions"]},
    "sessions-alone": {"steps": opened("settings.sessions"), "size": "1000x1100", "only_for_this_check": sessions(HERE), "words": ["Terminate all other sessions"]},
    # return-takes-what-the-search-found
    "time-zone-return": {
        "steps": [*opened("business.hours"), *tap("timezone", wait=2), "--type", "kath", "--wait", "1", "--key", "return", "--wait", "2"], "first": 10, "size": "1000x1100",
        "only_for_this_check": {BUSINESS + "business.hours.loom": {"loaded": None, "hours": WEEK, "zones": ZONES}},
        "words": ["London", "Kathmandu"],
    },
    "country-return": {
        "steps": [*opened("input.values"), "--type", "ger", "--wait", "1", "--key", "return", "--wait", "2"], "first": 8,
        "only_for_this_check": {VALUES + "input.values.loom": {"promptTitle": "Country", "values": COUNTRIES}},
        "words": ["Country", "Germany"],
    },
    # more-refused-changes-are-shown: nobody has this id, so the app itself refuses the request
    "username-refused": {
        "steps": [*opened("settings.username"), *tap("lab_archive", wait=2), *tap("primary", wait=4)], "first": 6,
        "only_for_this_check": {SETTINGS + "settings.username.loom": {"me": {"id": "7779999"}, "name": "lab_notes", "seeded": True, "usernames": {"username": "lab_notes", "items": [
            {"username": "lab_notes", "active": True, "editable": True}, {"username": "lab_news", "active": True, "editable": False}, {"username": "lab_archive", "active": False, "editable": False}]}}},
        "words": ["An error occurred"], "controls": ["lab_archive"],
    },
    # ai-editors-ask
    **{f"asks-{page}": {
        "steps": [*opened(page), *tap(field), "--type", " and more", "--wait", "1", *tap(leave, wait=2)], "first": 10, "size": "1000x900",
        "only_for_this_check": {f"{ASSISTANT}{page}.loom": data}, "words": ["Discard Changes", "and more"], "controls": [field],
    } for page, (field, leave, data) in ASKING.items()},
    # one-pack-reference: a sticker of the repository stands for the ones of the account
    "sticker-chat": {
        "steps": steps(f"--open chat.screen --peer {FRIEND} --wait 9"), "media": STICKER, "size": "1100x900",
    },
    "sticker-panel": {
        "steps": [*steps(f"--open chat.screen --peer {FRIEND} --wait 6"), *tap("k3.tap.entertainments", wait=6)], "media": STICKER, "size": "1100x900",
    },
    # First the panel, then an emoji and a sticker of the packs of the account as sent messages.
    "emoji-pack": {
        "steps": [*steps(f"--open chat.screen --peer {FRIEND} --wait 6"), *tap("k3.tap.entertainments", "pack_8800002", "a.set_8800002.8_8820002", wait=4), *steps("--key return --wait 5")], "first": 14, "media": STICKER, "size": "1100x900",
    },
    "sticker-pack": {
        "steps": [*steps(f"--open chat.screen --peer {FRIEND} --wait 6"), *tap("k3.tap.entertainments", wait=4), *steps("--click 918,864 --wait 4"), *steps("--click 846,334 --wait 5")], "first": 14, "media": STICKER, "size": "1100x900",
    },
    # Which emoji a sent message draws: of a pack with many frames, with text, two other ones of the pack, and an ordinary one.
    **{f"sent-emoji-{name}": {
        "steps": [*steps(f"--open chat.screen --peer {FRIEND} --wait 6"), *said, *steps("--key return --wait 2 --wait 1 --wait 1 --wait 1 --wait 1 --wait 1 --wait 1")], "media": STICKER, "size": "1100x900",
    } for name, said in {
        "alone": pack_emoji("8820002"), "with-text": [*pack_emoji("8820002"), "--type", " and a text", "--wait", "1"], "two": [*pack_emoji("8820003"), *tap("a.set_8800002.8_8820004")],
        "ordinary": [*tap("k3.tap.entertainments", wait=3), "--type", "\U0001F600", "--wait", "1"], "ordinary-with-text": [*tap("k3.tap.entertainments", wait=3), "--type", "\U0001F600 and a text", "--wait", "1"],
    }.items()},
    "message-lab": {
        "steps": steps(f"--open chat.screen --peer {MESSAGE_LAB} --wait 9"), "media": STICKER, "environment": {"TG_OFFLINE_SEED_MESSAGES": "1"}, "size": "1100x1600",
    },
}
