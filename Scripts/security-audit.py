#!/usr/bin/env python3
"""Query OSV for locked Ruby gems and upstream Sparkle advisories. No credentials needed."""
import argparse
import datetime
import json
from pathlib import Path
import re
import sys
import urllib.request

ROOT = Path(__file__).resolve().parent.parent

def fetch(url, body=None):
    data = None if body is None else json.dumps(body).encode()
    request = urllib.request.Request(url, data=data, headers={
        'Content-Type': 'application/json', 'User-Agent': 'MetaZ-dependency-audit/1.1.1'})
    with urllib.request.urlopen(request, timeout=45) as response:
        return json.load(response)

def version(value):
    return tuple(int(n) for n in value.strip().lstrip('v').split('.'))

def affected(current, expression):
    # GitHub ranges are comma-separated comparisons, or "All".
    if expression.lower() == 'all':
        return True
    for clause in expression.split(','):
        match = re.fullmatch(r'\s*(<=|>=|<|>|=)?\s*v?(\d+(?:\.\d+)*)\s*', clause)
        if not match:
            return None  # Do not silently treat an unfamiliar range as unaffected.
        op, target = match.groups()
        a, b = version(current), version(target)
        if not {'<': a < b, '<=': a <= b, '>': a > b, '>=': a >= b,
                '=': a == b, None: a == b}[op]:
            return False
    return True

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', default=str(ROOT / 'build/security-audit.json'))
    args = parser.parse_args()
    gems = re.findall(r'^    ([\w-]+) \(([^)]+)\)$', (ROOT / 'Gemfile.lock').read_text(), re.M)
    response = fetch('https://api.osv.dev/v1/querybatch', {'queries': [
        {'package': {'name': name, 'ecosystem': 'RubyGems'}, 'version': v} for name, v in gems]})
    if len(response.get("results", [])) != len(gems):
        raise ValueError("OSV returned an incomplete batch response")
    findings = []
    for (name, v), result in zip(gems, response['results']):
        for item in result.get('vulns', []):
            advisory = fetch('https://api.osv.dev/v1/vulns/' + item['id'])
            if advisory.get('withdrawn'):
                continue
            findings.append({'component': name, 'version': v, 'id': advisory['id'],
                'severity': advisory.get('database_specific', {}).get('severity', 'UNKNOWN').upper(),
                'summary': advisory.get('summary'), 'url': 'https://osv.dev/vulnerability/' + advisory['id']})
    sparkle = re.search(r'^version=([\d.]+)$', (ROOT / 'Scripts/bootstrap.bash').read_text(), re.M).group(1)
    advisories = fetch('https://api.github.com/repos/sparkle-project/Sparkle/security-advisories')
    for advisory in advisories:
        if advisory.get('withdrawn_at'):
            continue
        for item in advisory['vulnerabilities']:
            applies = affected(sparkle, item['vulnerable_version_range'])
            if applies is not False:
                findings.append({'component': 'Sparkle', 'version': sparkle, 'id': advisory['ghsa_id'],
                    'severity': advisory['severity'].upper() if applies else 'UNKNOWN',
                    'summary': advisory['summary'], 'url': advisory['html_url'],
                    'range': item['vulnerable_version_range']})
                break
    report = {'date': datetime.datetime.now(datetime.timezone.utc).isoformat(),
        'scope': {'RubyGems': dict(gems), 'Sparkle': sparkle}, 'findings': findings,
        'limitations': ['Native media-tool binaries and vendored Objective-C sources require manual review.',
            'Version matches do not establish exploitability; review SECURITY.md for reachability and mitigations.']}
    output = Path(args.output); output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, indent=2) + '\n')
    for finding in findings:
        print('{severity}: {component} {version}: {id} — {summary}'.format(**finding))
    print(f'Scanned {len(gems)} locked Ruby packages and Sparkle {sparkle}. Report: {output}')
    return 1 if any(f['severity'] in ('HIGH', 'CRITICAL', 'UNKNOWN') for f in findings) else 0

if __name__ == '__main__':
    try:
        sys.exit(main())
    except Exception as error:
        print(f'Audit incomplete: {error}', file=sys.stderr)
        sys.exit(2)
