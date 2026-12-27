"""What the app is asked to do. The steps are the options of a window in Loom's Devkit/desktop/README.md.

steps                 passed on as they are
environment           TG_OFFLINE_SEED_… of the made-up account
media                 files for the folder of --sample: name there, place in the repository
words                 texts whose presence goes into the summary
only_for_this_check   (file, old, new): data that the made-up account lacks, the same before and after
"""
LONG = ("A channel about the daily work in the lab. " * 8)[:300]


def steps(text):
    return text.split()


SCENARIOS = {
    "channel-over-limit": {
        "steps": [*steps("--open channel.create --wait 6 --tap name --wait 1"), "--type", "Lab News", *steps("--wait 1 --tap about --wait 1"), "--type", LONG,
                  *steps("--wait 2 --tap navigation.action.done --wait 0.15")],
        "words": ["New Channel", "Connecting"],
    },
}
