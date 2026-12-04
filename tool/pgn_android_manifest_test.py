#!/usr/bin/env python3
"""Keep PGN VIEW intents in the native importer, outside Flutter route handling.

Discovered by the existing *_test.py verification suite in both repositories.
This source contract needs no Android build; installed intent tests remain part
of release qualification.
"""
from __future__ import annotations

from pathlib import Path
import unittest
import xml.etree.ElementTree as ET


REPO = Path(__file__).resolve().parents[1]
ANDROID = '{http://schemas.android.com/apk/res/android}'
FLAG = 'flutter_deeplinking_enabled'
PGN_TYPES = {'application/x-chess-pgn', 'application/vnd.chess-pgn'}


def check_native_pgn_routing(manifest: ET.Element) -> None:
    activities = {
        item.get(ANDROID + 'name', '').split('.')[-1]: item
        for item in manifest.findall('./application/activity')
    }
    if not {'MainActivity', 'PgnViewerActivity'} <= activities.keys():
        raise ValueError('Keep separate launcher and native PGN viewer activities')
    launcher = activities['MainActivity']
    activity = activities['PgnViewerActivity']
    for item in [launcher, activity]:
        if (item.get(ANDROID + 'launchMode') != 'singleTop'
                or item.get(ANDROID + 'taskAffinity') != ''):
            raise ValueError('Keep singleTop and empty task affinity')
    for intent in launcher.findall('intent-filter'):
        actions = {item.get(ANDROID + 'name') for item in intent.findall('action')}
        if actions & {'android.intent.action.VIEW', 'android.intent.action.SEND'}:
            raise ValueError('External PGNs must not target the launcher activity')
    flags = [
        item for item in activity.findall('meta-data')
        if item.get(ANDROID + 'name') == FLAG
    ]
    if len(flags) != 1 or flags[0].get(ANDROID + 'value') != 'false':
        raise ValueError(
            'PgnViewerActivity must declare flutter_deeplinking_enabled=false: '
            'PGN content URIs belong to the native document importer'
        )
    accepted = set()
    for intent in activity.findall('intent-filter'):
        actions = {item.get(ANDROID + 'name') for item in intent.findall('action')}
        data = intent.findall('data')
        if ('android.intent.action.VIEW' in actions
                and any(item.get(ANDROID + 'scheme') == 'content' for item in data)):
            accepted.update(item.get(ANDROID + 'mimeType') for item in data)
    if not PGN_TYPES <= accepted:
        raise ValueError('Keep both native PGN content-URI VIEW intent types')


def fixture() -> ET.Element:
    return ET.fromstring('''
        <manifest xmlns:android="http://schemas.android.com/apk/res/android">
          <application android:label="Mobile Maia">
            <activity android:name=".PgnViewerActivity" android:launchMode="singleTop" android:taskAffinity="">
              <meta-data android:name="flutter_deeplinking_enabled" android:value="false" />
              <intent-filter>
                <action android:name="android.intent.action.VIEW" />
                <data android:scheme="content" />
                <data android:mimeType="application/x-chess-pgn" />
                <data android:mimeType="application/vnd.chess-pgn" />
              </intent-filter>
            </activity>
            <activity android:name=".MainActivity" android:launchMode="singleTop" android:taskAffinity="">
              <meta-data android:name="flutter_deeplinking_enabled" android:value="false" />
              <intent-filter><action android:name="android.intent.action.MAIN" /></intent-filter>
            </activity>
          </application>
        </manifest>
    ''')


class PgnAndroidManifestTest(unittest.TestCase):
    def test_repository_manifest_keeps_pgns_in_native_importer(self):
        path = REPO / 'android/app/src/main/AndroidManifest.xml'
        check_native_pgn_routing(ET.parse(path).getroot())

    def test_external_intents_cannot_target_launcher(self):
        root = fixture()
        viewer, launcher = root.findall('./application/activity')
        launcher.append(viewer.find('intent-filter'))
        with self.assertRaisesRegex(ValueError, 'must not target the launcher'):
            check_native_pgn_routing(root)

    def test_missing_opt_out_is_rejected_even_with_matching_comment(self):
        root = fixture()
        activity = root.find('./application/activity')
        activity.remove(activity.find('meta-data'))
        activity.append(ET.Comment('flutter_deeplinking_enabled=false'))
        with self.assertRaisesRegex(ValueError, 'flutter_deeplinking_enabled=false'):
            check_native_pgn_routing(root)

    def test_enabled_flutter_handler_is_rejected(self):
        root = fixture()
        root.find('./application/activity/meta-data').set(ANDROID + 'value', 'true')
        with self.assertRaisesRegex(ValueError, 'flutter_deeplinking_enabled=false'):
            check_native_pgn_routing(root)

    def test_application_level_flag_does_not_protect_viewer_activity(self):
        root = fixture()
        activity = root.find('./application/activity')
        flag = activity.find('meta-data')
        activity.remove(flag)
        root.find('application').append(flag)
        with self.assertRaisesRegex(ValueError, 'PgnViewerActivity must declare'):
            check_native_pgn_routing(root)

    def test_another_activity_flag_does_not_protect_main_activity(self):
        root = fixture()
        activity = root.find('./application/activity')
        flag = activity.find('meta-data')
        activity.remove(flag)
        other = ET.SubElement(root.find('application'), 'activity',
                              {ANDROID + 'name': '.OtherActivity'})
        other.append(flag)
        with self.assertRaisesRegex(ValueError, 'PgnViewerActivity must declare'):
            check_native_pgn_routing(root)

    def test_duplicate_flag_is_rejected(self):
        root = fixture()
        ET.SubElement(root.find('./application/activity'), 'meta-data',
                      {ANDROID + 'name': FLAG, ANDROID + 'value': 'true'})
        with self.assertRaisesRegex(ValueError, 'PgnViewerActivity must declare'):
            check_native_pgn_routing(root)

    def test_removing_native_view_filter_is_not_a_fix(self):
        root = fixture()
        activity = root.find('./application/activity')
        activity.remove(activity.find('intent-filter'))
        with self.assertRaisesRegex(ValueError, 'native PGN content-URI VIEW'):
            check_native_pgn_routing(root)

    def test_shared_contract_allows_channel_branding_and_full_activity_name(self):
        root = fixture()
        root.find('application').set(ANDROID + 'label', '${appLabel}')
        root.find('./application/activity').set(
            ANDROID + 'name', 'com.dash1971.maia_chess.PgnViewerActivity')
        check_native_pgn_routing(root)


if __name__ == '__main__':
    unittest.main()
