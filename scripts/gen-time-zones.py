#!/usr/bin/env python3
"""The list behind every "School time zone" picker, once for Swift and once for the extension.

  gen-time-zones.py         reads this Mac's time zone database and writes both copies
  gen-time-zones.py check   fails if the two copies differ (no database needed)

Only names and abbreviations are kept. What the clock says is always asked of the system, so a change of a country's rules needs no new list.
"""
import os, re, sys, zoneinfo
from datetime import datetime, timezone
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SWIFT, JS = os.path.join(ROOT, 'Shared/Sources/NexusCore/Logic/ZoneTable.swift'), os.path.join(ROOT, 'NexusExtension/src/core/zone-table.js')
DB = '/usr/share/zoneinfo'

# Where most people look first; these lead wherever two answers are equally good.
FIRST = '''America/Los_Angeles America/Denver America/Chicago America/New_York America/Phoenix America/Anchorage Pacific/Honolulu America/Toronto America/Vancouver America/Halifax
America/Mexico_City America/Sao_Paulo Europe/London Europe/Dublin Europe/Paris Europe/Berlin Europe/Madrid Europe/Rome Europe/Istanbul Africa/Lagos Africa/Johannesburg Asia/Dubai
Asia/Kolkata Asia/Singapore Asia/Shanghai Asia/Hong_Kong Asia/Tokyo Asia/Seoul Asia/Manila Australia/Sydney Pacific/Auckland'''.split()
# What a person may type that the database does not know: states, large cities, other spellings. Each word group is found by its beginning.
WORDS = {
 'America/Los_Angeles': 'California, Washington, Oregon, Nevada, San Francisco, San Diego, San Jose, Sacramento, Oakland, Seattle, Portland, Las Vegas',
 'America/Denver': 'Colorado, Utah, Montana, Wyoming, New Mexico, Salt Lake City, Albuquerque, El Paso',
 'America/Phoenix': 'Arizona, Tucson',
 'America/Chicago': 'Illinois, Texas, Houston, Dallas, Austin, San Antonio, Minnesota, Minneapolis, Wisconsin, Milwaukee, Missouri, St. Louis, Kansas City, Kansas, Iowa, Louisiana, New Orleans, Oklahoma, Arkansas, Alabama, Mississippi, Tennessee, Nashville, Memphis, Nebraska, Omaha, North Dakota, South Dakota',
 'America/New_York': 'NYC, Washington DC, District of Columbia, Boston, Massachusetts, Philadelphia, Pittsburgh, Pennsylvania, Atlanta, Georgia, Miami, Orlando, Florida, North Carolina, Charlotte, Raleigh, South Carolina, Virginia, West Virginia, Maryland, Baltimore, New Jersey, Connecticut, Ohio, Columbus, Cleveland, Cincinnati, Maine, Vermont, New Hampshire, Rhode Island, Delaware',
 'America/Detroit': 'Michigan, Ann Arbor', 'America/Indiana/Indianapolis': 'Indiana', 'America/Kentucky/Louisville': 'Kentucky, Lexington', 'America/Boise': 'Idaho', 'America/Anchorage': 'Alaska', 'Pacific/Honolulu': 'Hawaii',
 'America/Toronto': 'Ontario, Ottawa, Quebec, Montreal', 'America/Vancouver': 'British Columbia, Victoria, PST, PDT, PT', 'America/Edmonton': 'Alberta, Calgary', 'America/Winnipeg': 'Manitoba', 'America/Halifax': 'Nova Scotia',
 'America/Regina': 'Saskatchewan, Saskatoon', 'America/St_Johns': 'Newfoundland, Saint Johns', 'America/Moncton': 'New Brunswick', 'America/Sao_Paulo': 'Rio de Janeiro, Brasilia', 'America/Argentina/Buenos_Aires': 'Argentina',
 'Europe/London': 'UK, England, Scotland, Wales, Northern Ireland, Britain, Edinburgh, Manchester, Birmingham', 'Europe/Berlin': 'Munich, Hamburg, Frankfurt', 'Europe/Paris': 'Lyon', 'Europe/Madrid': 'Barcelona', 'Europe/Rome': 'Milan',
 'Europe/Zurich': 'Geneva', 'Europe/Kyiv': 'Kiev', 'Europe/Istanbul': 'Turkey, Ankara', 'Europe/Moscow': 'Saint Petersburg',
 'Asia/Dubai': 'UAE, Abu Dhabi, GST', 'Asia/Riyadh': 'Jeddah, AST', 'Asia/Kolkata': 'Calcutta, Delhi, New Delhi, Mumbai, Bombay, Bangalore, Bengaluru, Chennai, Hyderabad, Pune, Ahmedabad, Gurgaon, Noida',
 'Asia/Karachi': 'Lahore, Islamabad', 'Asia/Dhaka': 'BDT', 'Asia/Kathmandu': 'NPT', 'Asia/Shanghai': 'Beijing, Shenzhen, Guangzhou', 'Asia/Singapore': 'SGT', 'Asia/Kuala_Lumpur': 'MYT', 'Asia/Bangkok': 'ICT',
 'Asia/Ho_Chi_Minh': 'Saigon, Hanoi, ICT', 'Asia/Tokyo': 'Osaka, Kyoto', 'Asia/Seoul': 'South Korea', 'Asia/Jerusalem': 'Tel Aviv', 'Asia/Yangon': 'Rangoon', 'Asia/Taipei': '',
 'Australia/Sydney': 'New South Wales, Canberra, ACT', 'Australia/Melbourne': 'Victoria', 'Australia/Brisbane': 'Queensland', 'Australia/Adelaide': 'South Australia', 'Australia/Perth': 'Western Australia',
 'Australia/Hobart': 'Tasmania', 'Australia/Darwin': 'Northern Territory', 'Pacific/Auckland': 'Wellington', 'Africa/Johannesburg': 'Cape Town, Pretoria', 'Africa/Lagos': 'Abuja',
}
CITY = {'America/St_Johns': 'St. John’s', 'America/Sao_Paulo': 'São Paulo', 'Asia/Ho_Chi_Minh': 'Ho Chi Minh City', 'America/North_Dakota/Center': 'Center, North Dakota', 'America/Port-au-Prince': 'Port-au-Prince'}
COUNTRY = {'GB': 'United Kingdom', 'US': 'United States', 'KR': 'South Korea', 'KP': 'North Korea', 'TR': 'Türkiye', 'MM': 'Myanmar', 'CZ': 'Czechia', 'CD': 'DR Congo', 'CG': 'Congo', 'VA': 'Vatican City'}
COUNTRYWORDS = {'US': 'USA, US, America', 'GB': '', 'AE': 'Emirates'}
LONG = {'PST': 'Pacific Time', 'MST': 'Mountain Time', 'CST': 'Central Time', 'EST': 'Eastern Time', 'AKST': 'Alaska Time', 'HST': 'Hawaii Time', 'AST': 'Atlantic Time', 'NST': 'Newfoundland Time', 'CET': 'Central European Time', 'EET': 'Eastern European Time',
 'WET': 'Western European Time', 'MSK': 'Moscow Time', 'JST': 'Japan Time', 'KST': 'Korea Time', 'HKT': 'Hong Kong Time', 'PKT': 'Pakistan Time', 'AEST': 'Eastern Australia Time', 'ACST': 'Central Australia Time', 'AWST': 'Western Australia Time',
 'NZST': 'New Zealand Time', 'SAST': 'South Africa Time', 'CAT': 'Central Africa Time', 'EAT': 'East Africa Time', 'WAT': 'West Africa Time', 'SST': 'Samoa Time', 'WIB': 'Western Indonesia Time', 'WITA': 'Central Indonesia Time', 'WIT': 'Eastern Indonesia Time', 'GMT': 'Greenwich Mean Time'}
LONG_AT = {('CST', 'CN'): 'China Time', ('CST', 'MO'): 'China Time', ('CST', 'TW'): 'Taiwan Time', ('CST', 'CU'): 'Cuba Time', ('PST', 'PH'): 'Philippine Time', ('IST', 'IN'): 'India Time', ('IST', 'IL'): 'Israel Time', ('GMT', 'GB'): 'United Kingdom Time', ('GMT', 'IE'): 'Ireland Time'}
# Where the database's letters are not what people there say: British Columbia keeps summer time all year and still calls it Pacific.
SAID = {'America/Vancouver': 'Pacific Time'}
SHORT = {'PST': 'PT', 'MST': 'MT', 'CST': 'CT', 'EST': 'ET'}

def rows():
    names = dict(l.rstrip('\n').split('\t')[:2] for l in open(DB + '/iso3166.tab', encoding='utf-8') if l[0] != '#')
    zones = {}
    for l in open(DB + '/zone.tab', encoding='utf-8'):
        if l[0] != '#': c = l.rstrip('\n').split('\t'); zones[c[2]] = c[0]
    year, out = datetime.now(timezone.utc).year + 1, []
    for z in FIRST + sorted(set(zones) - set(FIRST)):
        cc, zi = zones[z], zoneinfo.ZoneInfo(z)
        seen = sorted({(t.utcoffset(), t.tzname()) for t in (datetime(year, m, 15, 12, tzinfo=zi) for m in range(1, 13))})
        ab = []
        for _, n in seen:
            if re.fullmatch('[A-Z]{3,5}', n) and n not in ab: ab.append(n)
        std = ab[0] if ab else ''
        name = LONG_AT.get((std, cc), LONG.get(std, ''))
        if z in SAID: name, ab, std = SAID[z], [], ''
        words = [w for w in [WORDS.get(z, ''), COUNTRYWORDS.get(cc, ''), SHORT.get(std, '') if cc in ('US', 'CA') else ''] if w]
        out.append('|'.join([z, CITY.get(z, z.split('/')[-1].replace('_', ' ')), COUNTRY.get(cc, names[cc]), name, ' '.join(ab), ', '.join(words)]))
    old, link = {}, {}
    for l in open(DB + '/tzdata.zi'):
        if l.startswith('L '): _, to, a = l.split(); link[a] = to
    for a in link:
        if a in zones: continue
        to = link[a]
        while to not in zones and to in link: to = link[to]
        if to in zones: old.setdefault(to, []).append(a)
    # An old name of a place that is only a link of another zone in the list (Asia/Calcutta and Asia/Kolkata) is still that place.
    return out, sorted(f'{a}>{t}' for t, l in old.items() for a in l)

def block(path):
    t = open(path, encoding='utf-8').read(); return re.search(r'// table\n(.*?)// end', t, re.S).group(1)
def lines(b): return [l for l in b.replace('"""', '').replace('`', '').split('\n') if '|' in l or '>' in l]

if 'check' in sys.argv:
    a, b = lines(block(SWIFT)), lines(block(JS))
    if a != b or len(a) < 400: sys.exit('The two time zone lists differ: run scripts/gen-time-zones.py')
    print(f'Time zone lists agree ({len(a)} lines).'); sys.exit()
r, old = rows()
note = 'Made by scripts/gen-time-zones.py from the public domain time zone database. Do not edit.'
open(SWIFT, 'w', encoding='utf-8').write(f'''// {note}
// id|city|country|name|abbreviations, standard time first|other words
enum ZoneTable {{
// table
static let rows = """
{chr(10).join(r)}
"""
static let old = """
{chr(10).join(old)}
"""
// end
}}
''')
open(JS, 'w', encoding='utf-8').write(f'''// {note}
// id|city|country|name|abbreviations, standard time first|other words
(function (root) {{
  'use strict';
// table
const rows = `
{chr(10).join(r)}
`;
const old = `
{chr(10).join(old)}
`;
// end
  root.NexusZoneTable = {{ rows, old }};
}})(globalThis);
''')
print(len(r), 'zones,', len(old), 'old names')
