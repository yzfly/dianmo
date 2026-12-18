"""Pool raw observations from repeated same-machine runs of the same DEBs."""
import json
import statistics
import sys
from pathlib import Path


def describe(values):
    values.sort()
    return dict(n=len(values), median=statistics.median(values),
                p95=values[(95 * len(values) - 1) // 100], maximum=values[-1])


def summarize(records):
    out = []
    for items in zip(*(doc['results'] for doc in records), strict=True):
        if len({entry['sha256'] for entry in items}) != 1:
            raise ValueError('Different package contents or order')
        samples = [s for entry in items for s in entry['samples']]
        batches = [s for s in samples if 'memory_kib' in s]
        stats = dict(sha256=items[0]['sha256'], filename=items[0]['filename'])
        stats['launch_ms'] = describe([s['launch_ms'] for s in samples])
        for key in ('ni_paint_ms', 'commit_ms'):
            stats[key] = describe([v for s in batches for v in s[key]])
        for key in ('cpu_ms_phrase', 'idle_cpu_pct'):
            stats[key] = describe([s[key] for s in batches])
        for key in ('Pss', 'Rss', 'Private_Dirty'):
            stats[key + '_MiB'] = describe([s['memory_kib'][key] / 1024 for s in batches])
        stats['idle_seconds'] = sum(s['idle_seconds'] for s in batches)
        stats['idle_total_cpu_ms'] = sum(s['idle_seconds'] * s['idle_cpu_pct'] * 10 for s in batches)
        out.append(stats)
    return out


if __name__ == '__main__':
    if len(sys.argv) < 2:
        raise SystemExit('Pass one or more raw desktop benchmark JSON files')
    docs = [json.loads(Path(arg).read_text()) for arg in sys.argv[1:]]
    if len({(d['machine'], d['kernel'], d['ticks_per_second']) for d in docs}) != 1:
        raise SystemExit('Use matching machine, kernel and CPU clock resolution')
    print(json.dumps(summarize(docs), indent=2))
