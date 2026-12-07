#!/usr/bin/env python3
"""Check catalog keys and ICU placeholder names before generating Dart.

This complements Flutter's ICU parser and widget tests. It does not establish
linguistic quality or prove that every runtime error has been localized.
"""
from __future__ import annotations
import argparse
import json
import re
from pathlib import Path

LOCALES = ('en', 'ja', 'zh', 'ko', 'es', 'de', 'fr', 'ru', 'hi', 'pt')
ARGUMENT = re.compile(r'\{([A-Za-z][A-Za-z0-9_]*)(?=\s*[,}])')


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f'duplicate JSON key: {key}')
        result[key] = value
    return result


def catalogs(root):
    return {lang: json.loads((root / f'lib/l10n/app_{lang}.arb').read_text(),
                             object_pairs_hook=unique_object) for lang in LOCALES}


def check(root):
    errors = []
    try:
        data = catalogs(root)
    except (OSError, ValueError) as error:
        return [str(error)]
    keys = {key for key in data['en'] if not key.startswith('@')}
    for lang, catalog in data.items():
        actual = {key for key in catalog if not key.startswith('@')}
        if actual != keys:
            errors.append(f'{lang}: missing={sorted(keys - actual)}, extra={sorted(actual - keys)}')
        if catalog.get('@@locale') != lang:
            errors.append(f'{lang}: wrong @@locale')
        for key in sorted(keys & actual):
            message = catalog[key]
            if not isinstance(message, str) or not message.strip():
                errors.append(f'{lang}.{key}: empty/non-string message')
                continue
            meta = data['en'].get('@' + key, {})
            expected = set(meta.get('placeholders', {}))
            used = set(ARGUMENT.findall(message))
            if expected != used:
                errors.append(f'{lang}.{key}: placeholders {sorted(used)} != {sorted(expected)}')
    return errors


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, default=Path(__file__).resolve().parents[1])
    args = parser.parse_args()
    errors = check(args.root)
    for error in errors:
        print(error)
    if errors:
        return 1
    count = sum(not key.startswith('@') for key in catalogs(args.root)['en'])
    print(f'Localization contracts pass: {count} messages in {len(LOCALES)} catalogs.')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
