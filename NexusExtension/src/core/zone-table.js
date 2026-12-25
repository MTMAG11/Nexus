// Made by scripts/gen-time-zones.py from the public domain time zone database. Do not edit.
// id|city|country|name|abbreviations, standard time first|other words
(function (root) {
  'use strict';
// table
const rows = `
America/Los_Angeles|Los Angeles|United States|Pacific Time|PST PDT|California, Washington, Oregon, Nevada, San Francisco, San Diego, San Jose, Sacramento, Oakland, Seattle, Portland, Las Vegas, USA, US, America, PT
America/Denver|Denver|United States|Mountain Time|MST MDT|Colorado, Utah, Montana, Wyoming, New Mexico, Salt Lake City, Albuquerque, El Paso, USA, US, America, MT
America/Chicago|Chicago|United States|Central Time|CST CDT|Illinois, Texas, Houston, Dallas, Austin, San Antonio, Minnesota, Minneapolis, Wisconsin, Milwaukee, Missouri, St. Louis, Kansas City, Kansas, Iowa, Louisiana, New Orleans, Oklahoma, Arkansas, Alabama, Mississippi, Tennessee, Nashville, Memphis, Nebraska, Omaha, North Dakota, South Dakota, USA, US, America, CT
America/New_York|New York|United States|Eastern Time|EST EDT|NYC, Washington DC, District of Columbia, Boston, Massachusetts, Philadelphia, Pittsburgh, Pennsylvania, Atlanta, Georgia, Miami, Orlando, Florida, North Carolina, Charlotte, Raleigh, South Carolina, Virginia, West Virginia, Maryland, Baltimore, New Jersey, Connecticut, Ohio, Columbus, Cleveland, Cincinnati, Maine, Vermont, New Hampshire, Rhode Island, Delaware, USA, US, America, ET
America/Phoenix|Phoenix|United States|Mountain Time|MST|Arizona, Tucson, USA, US, America, MT
America/Anchorage|Anchorage|United States|Alaska Time|AKST AKDT|Alaska, USA, US, America
Pacific/Honolulu|Honolulu|United States|Hawaii Time|HST|Hawaii, USA, US, America
America/Toronto|Toronto|Canada|Eastern Time|EST EDT|Ontario, Ottawa, Quebec, Montreal, ET
America/Vancouver|Vancouver|Canada|Pacific Time||British Columbia, Victoria, PST, PDT, PT
America/Halifax|Halifax|Canada|Atlantic Time|AST ADT|Nova Scotia
America/Mexico_City|Mexico City|Mexico|Central Time|CST|
America/Sao_Paulo|São Paulo|Brazil|||Rio de Janeiro, Brasilia
Europe/London|London|United Kingdom|United Kingdom Time|GMT BST|UK, England, Scotland, Wales, Northern Ireland, Britain, Edinburgh, Manchester, Birmingham
Europe/Dublin|Dublin|Ireland|Ireland Time|GMT IST|
Europe/Paris|Paris|France|Central European Time|CET CEST|Lyon
Europe/Berlin|Berlin|Germany|Central European Time|CET CEST|Munich, Hamburg, Frankfurt
Europe/Madrid|Madrid|Spain|Central European Time|CET CEST|Barcelona
Europe/Rome|Rome|Italy|Central European Time|CET CEST|Milan
Europe/Istanbul|Istanbul|Türkiye|||Turkey, Ankara
Africa/Lagos|Lagos|Nigeria|West Africa Time|WAT|Abuja
Africa/Johannesburg|Johannesburg|South Africa|South Africa Time|SAST|Cape Town, Pretoria
Asia/Dubai|Dubai|United Arab Emirates|||UAE, Abu Dhabi, GST, Emirates
Asia/Kolkata|Kolkata|India|India Time|IST|Calcutta, Delhi, New Delhi, Mumbai, Bombay, Bangalore, Bengaluru, Chennai, Hyderabad, Pune, Ahmedabad, Gurgaon, Noida
Asia/Singapore|Singapore|Singapore|||SGT
Asia/Shanghai|Shanghai|China|China Time|CST|Beijing, Shenzhen, Guangzhou
Asia/Hong_Kong|Hong Kong|Hong Kong|Hong Kong Time|HKT|
Asia/Tokyo|Tokyo|Japan|Japan Time|JST|Osaka, Kyoto
Asia/Seoul|Seoul|South Korea|Korea Time|KST|South Korea
Asia/Manila|Manila|Philippines|Philippine Time|PST|
Australia/Sydney|Sydney|Australia|Eastern Australia Time|AEST AEDT|New South Wales, Canberra, ACT
Pacific/Auckland|Auckland|New Zealand|New Zealand Time|NZST NZDT|Wellington
Africa/Abidjan|Abidjan|Côte d’Ivoire|Greenwich Mean Time|GMT|
Africa/Accra|Accra|Ghana|Greenwich Mean Time|GMT|
Africa/Addis_Ababa|Addis Ababa|Ethiopia|East Africa Time|EAT|
Africa/Algiers|Algiers|Algeria|Central European Time|CET|
Africa/Asmara|Asmara|Eritrea|East Africa Time|EAT|
Africa/Bamako|Bamako|Mali|Greenwich Mean Time|GMT|
Africa/Bangui|Bangui|Central African Rep.|West Africa Time|WAT|
Africa/Banjul|Banjul|Gambia|Greenwich Mean Time|GMT|
Africa/Bissau|Bissau|Guinea-Bissau|Greenwich Mean Time|GMT|
Africa/Blantyre|Blantyre|Malawi|Central Africa Time|CAT|
Africa/Brazzaville|Brazzaville|Congo|West Africa Time|WAT|
Africa/Bujumbura|Bujumbura|Burundi|Central Africa Time|CAT|
Africa/Cairo|Cairo|Egypt|Eastern European Time|EET EEST|
Africa/Casablanca|Casablanca|Morocco|||
Africa/Ceuta|Ceuta|Spain|Central European Time|CET CEST|
Africa/Conakry|Conakry|Guinea|Greenwich Mean Time|GMT|
Africa/Dakar|Dakar|Senegal|Greenwich Mean Time|GMT|
Africa/Dar_es_Salaam|Dar es Salaam|Tanzania|East Africa Time|EAT|
Africa/Djibouti|Djibouti|Djibouti|East Africa Time|EAT|
Africa/Douala|Douala|Cameroon|West Africa Time|WAT|
Africa/El_Aaiun|El Aaiun|Western Sahara|||
Africa/Freetown|Freetown|Sierra Leone|Greenwich Mean Time|GMT|
Africa/Gaborone|Gaborone|Botswana|Central Africa Time|CAT|
Africa/Harare|Harare|Zimbabwe|Central Africa Time|CAT|
Africa/Juba|Juba|South Sudan|Central Africa Time|CAT|
Africa/Kampala|Kampala|Uganda|East Africa Time|EAT|
Africa/Khartoum|Khartoum|Sudan|Central Africa Time|CAT|
Africa/Kigali|Kigali|Rwanda|Central Africa Time|CAT|
Africa/Kinshasa|Kinshasa|DR Congo|West Africa Time|WAT|
Africa/Libreville|Libreville|Gabon|West Africa Time|WAT|
Africa/Lome|Lome|Togo|Greenwich Mean Time|GMT|
Africa/Luanda|Luanda|Angola|West Africa Time|WAT|
Africa/Lubumbashi|Lubumbashi|DR Congo|Central Africa Time|CAT|
Africa/Lusaka|Lusaka|Zambia|Central Africa Time|CAT|
Africa/Malabo|Malabo|Equatorial Guinea|West Africa Time|WAT|
Africa/Maputo|Maputo|Mozambique|Central Africa Time|CAT|
Africa/Maseru|Maseru|Lesotho|South Africa Time|SAST|
Africa/Mbabane|Mbabane|Eswatini (Swaziland)|South Africa Time|SAST|
Africa/Mogadishu|Mogadishu|Somalia|East Africa Time|EAT|
Africa/Monrovia|Monrovia|Liberia|Greenwich Mean Time|GMT|
Africa/Nairobi|Nairobi|Kenya|East Africa Time|EAT|
Africa/Ndjamena|Ndjamena|Chad|West Africa Time|WAT|
Africa/Niamey|Niamey|Niger|West Africa Time|WAT|
Africa/Nouakchott|Nouakchott|Mauritania|Greenwich Mean Time|GMT|
Africa/Ouagadougou|Ouagadougou|Burkina Faso|Greenwich Mean Time|GMT|
Africa/Porto-Novo|Porto-Novo|Benin|West Africa Time|WAT|
Africa/Sao_Tome|Sao Tome|Sao Tome & Principe|Greenwich Mean Time|GMT|
Africa/Tripoli|Tripoli|Libya|Eastern European Time|EET|
Africa/Tunis|Tunis|Tunisia|Central European Time|CET|
Africa/Windhoek|Windhoek|Namibia|Central Africa Time|CAT|
America/Adak|Adak|United States|Hawaii Time|HST HDT|USA, US, America
America/Anguilla|Anguilla|Anguilla|Atlantic Time|AST|
America/Antigua|Antigua|Antigua & Barbuda|Atlantic Time|AST|
America/Araguaina|Araguaina|Brazil|||
America/Argentina/Buenos_Aires|Buenos Aires|Argentina|||Argentina
America/Argentina/Catamarca|Catamarca|Argentina|||
America/Argentina/Cordoba|Cordoba|Argentina|||
America/Argentina/Jujuy|Jujuy|Argentina|||
America/Argentina/La_Rioja|La Rioja|Argentina|||
America/Argentina/Mendoza|Mendoza|Argentina|||
America/Argentina/Rio_Gallegos|Rio Gallegos|Argentina|||
America/Argentina/Salta|Salta|Argentina|||
America/Argentina/San_Juan|San Juan|Argentina|||
America/Argentina/San_Luis|San Luis|Argentina|||
America/Argentina/Tucuman|Tucuman|Argentina|||
America/Argentina/Ushuaia|Ushuaia|Argentina|||
America/Aruba|Aruba|Aruba|Atlantic Time|AST|
America/Asuncion|Asuncion|Paraguay|||
America/Atikokan|Atikokan|Canada|Eastern Time|EST|ET
America/Bahia|Bahia|Brazil|||
America/Bahia_Banderas|Bahia Banderas|Mexico|Central Time|CST|
America/Barbados|Barbados|Barbados|Atlantic Time|AST|
America/Belem|Belem|Brazil|||
America/Belize|Belize|Belize|Central Time|CST|
America/Blanc-Sablon|Blanc-Sablon|Canada|Atlantic Time|AST|
America/Boa_Vista|Boa Vista|Brazil|||
America/Bogota|Bogota|Colombia|||
America/Boise|Boise|United States|Mountain Time|MST MDT|Idaho, USA, US, America, MT
America/Cambridge_Bay|Cambridge Bay|Canada|Mountain Time|MST MDT|MT
America/Campo_Grande|Campo Grande|Brazil|||
America/Cancun|Cancun|Mexico|Eastern Time|EST|
America/Caracas|Caracas|Venezuela|||
America/Cayenne|Cayenne|French Guiana|||
America/Cayman|Cayman|Cayman Islands|Eastern Time|EST|
America/Chihuahua|Chihuahua|Mexico|Central Time|CST|
America/Ciudad_Juarez|Ciudad Juarez|Mexico|Mountain Time|MST MDT|
America/Costa_Rica|Costa Rica|Costa Rica|Central Time|CST|
America/Coyhaique|Coyhaique|Chile|||
America/Creston|Creston|Canada|Mountain Time|MST|MT
America/Cuiaba|Cuiaba|Brazil|||
America/Curacao|Curacao|Curaçao|Atlantic Time|AST|
America/Danmarkshavn|Danmarkshavn|Greenland|Greenwich Mean Time|GMT|
America/Dawson|Dawson|Canada|Mountain Time|MST|MT
America/Dawson_Creek|Dawson Creek|Canada|Mountain Time|MST|MT
America/Detroit|Detroit|United States|Eastern Time|EST EDT|Michigan, Ann Arbor, USA, US, America, ET
America/Dominica|Dominica|Dominica|Atlantic Time|AST|
America/Edmonton|Edmonton|Canada|Central Time|CST|Alberta, Calgary, CT
America/Eirunepe|Eirunepe|Brazil|||
America/El_Salvador|El Salvador|El Salvador|Central Time|CST|
America/Fort_Nelson|Fort Nelson|Canada|Mountain Time|MST|MT
America/Fortaleza|Fortaleza|Brazil|||
America/Glace_Bay|Glace Bay|Canada|Atlantic Time|AST ADT|
America/Goose_Bay|Goose Bay|Canada|Atlantic Time|AST ADT|
America/Grand_Turk|Grand Turk|Turks & Caicos Is|Eastern Time|EST EDT|
America/Grenada|Grenada|Grenada|Atlantic Time|AST|
America/Guadeloupe|Guadeloupe|Guadeloupe|Atlantic Time|AST|
America/Guatemala|Guatemala|Guatemala|Central Time|CST|
America/Guayaquil|Guayaquil|Ecuador|||
America/Guyana|Guyana|Guyana|||
America/Havana|Havana|Cuba|Cuba Time|CST CDT|
America/Hermosillo|Hermosillo|Mexico|Mountain Time|MST|
America/Indiana/Indianapolis|Indianapolis|United States|Eastern Time|EST EDT|Indiana, USA, US, America, ET
America/Indiana/Knox|Knox|United States|Central Time|CST CDT|USA, US, America, CT
America/Indiana/Marengo|Marengo|United States|Eastern Time|EST EDT|USA, US, America, ET
America/Indiana/Petersburg|Petersburg|United States|Eastern Time|EST EDT|USA, US, America, ET
America/Indiana/Tell_City|Tell City|United States|Central Time|CST CDT|USA, US, America, CT
America/Indiana/Vevay|Vevay|United States|Eastern Time|EST EDT|USA, US, America, ET
America/Indiana/Vincennes|Vincennes|United States|Eastern Time|EST EDT|USA, US, America, ET
America/Indiana/Winamac|Winamac|United States|Eastern Time|EST EDT|USA, US, America, ET
America/Inuvik|Inuvik|Canada|Central Time|CST|CT
America/Iqaluit|Iqaluit|Canada|Eastern Time|EST EDT|ET
America/Jamaica|Jamaica|Jamaica|Eastern Time|EST|
America/Juneau|Juneau|United States|Alaska Time|AKST AKDT|USA, US, America
America/Kentucky/Louisville|Louisville|United States|Eastern Time|EST EDT|Kentucky, Lexington, USA, US, America, ET
America/Kentucky/Monticello|Monticello|United States|Eastern Time|EST EDT|USA, US, America, ET
America/Kralendijk|Kralendijk|Caribbean NL|Atlantic Time|AST|
America/La_Paz|La Paz|Bolivia|||
America/Lima|Lima|Peru|||
America/Lower_Princes|Lower Princes|St Maarten (Dutch)|Atlantic Time|AST|
America/Maceio|Maceio|Brazil|||
America/Managua|Managua|Nicaragua|Central Time|CST|
America/Manaus|Manaus|Brazil|||
America/Marigot|Marigot|St Martin (French)|Atlantic Time|AST|
America/Martinique|Martinique|Martinique|Atlantic Time|AST|
America/Matamoros|Matamoros|Mexico|Central Time|CST CDT|
America/Mazatlan|Mazatlan|Mexico|Mountain Time|MST|
America/Menominee|Menominee|United States|Central Time|CST CDT|USA, US, America, CT
America/Merida|Merida|Mexico|Central Time|CST|
America/Metlakatla|Metlakatla|United States|Alaska Time|AKST AKDT|USA, US, America
America/Miquelon|Miquelon|St Pierre & Miquelon|||
America/Moncton|Moncton|Canada|Atlantic Time|AST ADT|New Brunswick
America/Monterrey|Monterrey|Mexico|Central Time|CST|
America/Montevideo|Montevideo|Uruguay|||
America/Montserrat|Montserrat|Montserrat|Atlantic Time|AST|
America/Nassau|Nassau|Bahamas|Eastern Time|EST EDT|
America/Nome|Nome|United States|Alaska Time|AKST AKDT|USA, US, America
America/Noronha|Noronha|Brazil|||
America/North_Dakota/Beulah|Beulah|United States|Central Time|CST CDT|USA, US, America, CT
America/North_Dakota/Center|Center, North Dakota|United States|Central Time|CST CDT|USA, US, America, CT
America/North_Dakota/New_Salem|New Salem|United States|Central Time|CST CDT|USA, US, America, CT
America/Nuuk|Nuuk|Greenland|||
America/Ojinaga|Ojinaga|Mexico|Central Time|CST CDT|
America/Panama|Panama|Panama|Eastern Time|EST|
America/Paramaribo|Paramaribo|Suriname|||
America/Port-au-Prince|Port-au-Prince|Haiti|Eastern Time|EST EDT|
America/Port_of_Spain|Port of Spain|Trinidad & Tobago|Atlantic Time|AST|
America/Porto_Velho|Porto Velho|Brazil|||
America/Puerto_Rico|Puerto Rico|Puerto Rico|Atlantic Time|AST|
America/Punta_Arenas|Punta Arenas|Chile|||
America/Rankin_Inlet|Rankin Inlet|Canada|Central Time|CST CDT|CT
America/Recife|Recife|Brazil|||
America/Regina|Regina|Canada|Central Time|CST|Saskatchewan, Saskatoon, CT
America/Resolute|Resolute|Canada|Central Time|CST CDT|CT
America/Rio_Branco|Rio Branco|Brazil|||
America/Santarem|Santarem|Brazil|||
America/Santiago|Santiago|Chile|||
America/Santo_Domingo|Santo Domingo|Dominican Republic|Atlantic Time|AST|
America/Scoresbysund|Scoresbysund|Greenland|||
America/Sitka|Sitka|United States|Alaska Time|AKST AKDT|USA, US, America
America/St_Barthelemy|St Barthelemy|St Barthelemy|Atlantic Time|AST|
America/St_Johns|St. John’s|Canada|Newfoundland Time|NST NDT|Newfoundland, Saint Johns
America/St_Kitts|St Kitts|St Kitts & Nevis|Atlantic Time|AST|
America/St_Lucia|St Lucia|St Lucia|Atlantic Time|AST|
America/St_Thomas|St Thomas|Virgin Islands (US)|Atlantic Time|AST|
America/St_Vincent|St Vincent|St Vincent|Atlantic Time|AST|
America/Swift_Current|Swift Current|Canada|Central Time|CST|CT
America/Tegucigalpa|Tegucigalpa|Honduras|Central Time|CST|
America/Thule|Thule|Greenland|Atlantic Time|AST ADT|
America/Tijuana|Tijuana|Mexico|Pacific Time|PST PDT|
America/Tortola|Tortola|Virgin Islands (UK)|Atlantic Time|AST|
America/Whitehorse|Whitehorse|Canada|Mountain Time|MST|MT
America/Winnipeg|Winnipeg|Canada|Eastern Time|EST|Manitoba, ET
America/Yakutat|Yakutat|United States|Alaska Time|AKST AKDT|USA, US, America
Antarctica/Casey|Casey|Antarctica|||
Antarctica/Davis|Davis|Antarctica|||
Antarctica/DumontDUrville|DumontDUrville|Antarctica|||
Antarctica/Macquarie|Macquarie|Australia|Eastern Australia Time|AEST AEDT|
Antarctica/Mawson|Mawson|Antarctica|||
Antarctica/McMurdo|McMurdo|Antarctica|New Zealand Time|NZST NZDT|
Antarctica/Palmer|Palmer|Antarctica|||
Antarctica/Rothera|Rothera|Antarctica|||
Antarctica/Syowa|Syowa|Antarctica|||
Antarctica/Troll|Troll|Antarctica|||
Antarctica/Vostok|Vostok|Antarctica|||
Arctic/Longyearbyen|Longyearbyen|Svalbard & Jan Mayen|Central European Time|CET CEST|
Asia/Aden|Aden|Yemen|||
Asia/Almaty|Almaty|Kazakhstan|||
Asia/Amman|Amman|Jordan|||
Asia/Anadyr|Anadyr|Russia|||
Asia/Aqtau|Aqtau|Kazakhstan|||
Asia/Aqtobe|Aqtobe|Kazakhstan|||
Asia/Ashgabat|Ashgabat|Turkmenistan|||
Asia/Atyrau|Atyrau|Kazakhstan|||
Asia/Baghdad|Baghdad|Iraq|||
Asia/Bahrain|Bahrain|Bahrain|||
Asia/Baku|Baku|Azerbaijan|||
Asia/Bangkok|Bangkok|Thailand|||ICT
Asia/Barnaul|Barnaul|Russia|||
Asia/Beirut|Beirut|Lebanon|Eastern European Time|EET EEST|
Asia/Bishkek|Bishkek|Kyrgyzstan|||
Asia/Brunei|Brunei|Brunei|||
Asia/Chita|Chita|Russia|||
Asia/Colombo|Colombo|Sri Lanka|||
Asia/Damascus|Damascus|Syria|||
Asia/Dhaka|Dhaka|Bangladesh|||BDT
Asia/Dili|Dili|East Timor|||
Asia/Dushanbe|Dushanbe|Tajikistan|||
Asia/Famagusta|Famagusta|Cyprus|Eastern European Time|EET EEST|
Asia/Gaza|Gaza|Palestine|Eastern European Time|EET EEST|
Asia/Hebron|Hebron|Palestine|Eastern European Time|EET EEST|
Asia/Ho_Chi_Minh|Ho Chi Minh City|Vietnam|||Saigon, Hanoi, ICT
Asia/Hovd|Hovd|Mongolia|||
Asia/Irkutsk|Irkutsk|Russia|||
Asia/Jakarta|Jakarta|Indonesia|Western Indonesia Time|WIB|
Asia/Jayapura|Jayapura|Indonesia|Eastern Indonesia Time|WIT|
Asia/Jerusalem|Jerusalem|Israel|Israel Time|IST IDT|Tel Aviv
Asia/Kabul|Kabul|Afghanistan|||
Asia/Kamchatka|Kamchatka|Russia|||
Asia/Karachi|Karachi|Pakistan|Pakistan Time|PKT|Lahore, Islamabad
Asia/Kathmandu|Kathmandu|Nepal|||NPT
Asia/Khandyga|Khandyga|Russia|||
Asia/Krasnoyarsk|Krasnoyarsk|Russia|||
Asia/Kuala_Lumpur|Kuala Lumpur|Malaysia|||MYT
Asia/Kuching|Kuching|Malaysia|||
Asia/Kuwait|Kuwait|Kuwait|||
Asia/Macau|Macau|Macau|China Time|CST|
Asia/Magadan|Magadan|Russia|||
Asia/Makassar|Makassar|Indonesia|Central Indonesia Time|WITA|
Asia/Muscat|Muscat|Oman|||
Asia/Nicosia|Nicosia|Cyprus|Eastern European Time|EET EEST|
Asia/Novokuznetsk|Novokuznetsk|Russia|||
Asia/Novosibirsk|Novosibirsk|Russia|||
Asia/Omsk|Omsk|Russia|||
Asia/Oral|Oral|Kazakhstan|||
Asia/Phnom_Penh|Phnom Penh|Cambodia|||
Asia/Pontianak|Pontianak|Indonesia|Western Indonesia Time|WIB|
Asia/Pyongyang|Pyongyang|North Korea|Korea Time|KST|
Asia/Qatar|Qatar|Qatar|||
Asia/Qostanay|Qostanay|Kazakhstan|||
Asia/Qyzylorda|Qyzylorda|Kazakhstan|||
Asia/Riyadh|Riyadh|Saudi Arabia|||Jeddah, AST
Asia/Sakhalin|Sakhalin|Russia|||
Asia/Samarkand|Samarkand|Uzbekistan|||
Asia/Srednekolymsk|Srednekolymsk|Russia|||
Asia/Taipei|Taipei|Taiwan|Taiwan Time|CST|
Asia/Tashkent|Tashkent|Uzbekistan|||
Asia/Tbilisi|Tbilisi|Georgia|||
Asia/Tehran|Tehran|Iran|||
Asia/Thimphu|Thimphu|Bhutan|||
Asia/Tomsk|Tomsk|Russia|||
Asia/Ulaanbaatar|Ulaanbaatar|Mongolia|||
Asia/Urumqi|Urumqi|China|||
Asia/Ust-Nera|Ust-Nera|Russia|||
Asia/Vientiane|Vientiane|Laos|||
Asia/Vladivostok|Vladivostok|Russia|||
Asia/Yakutsk|Yakutsk|Russia|||
Asia/Yangon|Yangon|Myanmar|||Rangoon
Asia/Yekaterinburg|Yekaterinburg|Russia|||
Asia/Yerevan|Yerevan|Armenia|||
Atlantic/Azores|Azores|Portugal|||
Atlantic/Bermuda|Bermuda|Bermuda|Atlantic Time|AST ADT|
Atlantic/Canary|Canary|Spain|Western European Time|WET WEST|
Atlantic/Cape_Verde|Cape Verde|Cape Verde|||
Atlantic/Faroe|Faroe|Faroe Islands|Western European Time|WET WEST|
Atlantic/Madeira|Madeira|Portugal|Western European Time|WET WEST|
Atlantic/Reykjavik|Reykjavik|Iceland|Greenwich Mean Time|GMT|
Atlantic/South_Georgia|South Georgia|South Georgia & the South Sandwich Islands|||
Atlantic/St_Helena|St Helena|St Helena|Greenwich Mean Time|GMT|
Atlantic/Stanley|Stanley|Falkland Islands|||
Australia/Adelaide|Adelaide|Australia|Central Australia Time|ACST ACDT|South Australia
Australia/Brisbane|Brisbane|Australia|Eastern Australia Time|AEST|Queensland
Australia/Broken_Hill|Broken Hill|Australia|Central Australia Time|ACST ACDT|
Australia/Darwin|Darwin|Australia|Central Australia Time|ACST|Northern Territory
Australia/Eucla|Eucla|Australia|||
Australia/Hobart|Hobart|Australia|Eastern Australia Time|AEST AEDT|Tasmania
Australia/Lindeman|Lindeman|Australia|Eastern Australia Time|AEST|
Australia/Lord_Howe|Lord Howe|Australia|||
Australia/Melbourne|Melbourne|Australia|Eastern Australia Time|AEST AEDT|Victoria
Australia/Perth|Perth|Australia|Western Australia Time|AWST|Western Australia
Europe/Amsterdam|Amsterdam|Netherlands|Central European Time|CET CEST|
Europe/Andorra|Andorra|Andorra|Central European Time|CET CEST|
Europe/Astrakhan|Astrakhan|Russia|||
Europe/Athens|Athens|Greece|Eastern European Time|EET EEST|
Europe/Belgrade|Belgrade|Serbia|Central European Time|CET CEST|
Europe/Bratislava|Bratislava|Slovakia|Central European Time|CET CEST|
Europe/Brussels|Brussels|Belgium|Central European Time|CET CEST|
Europe/Bucharest|Bucharest|Romania|Eastern European Time|EET EEST|
Europe/Budapest|Budapest|Hungary|Central European Time|CET CEST|
Europe/Busingen|Busingen|Germany|Central European Time|CET CEST|
Europe/Chisinau|Chisinau|Moldova|Eastern European Time|EET EEST|
Europe/Copenhagen|Copenhagen|Denmark|Central European Time|CET CEST|
Europe/Gibraltar|Gibraltar|Gibraltar|Central European Time|CET CEST|
Europe/Guernsey|Guernsey|Guernsey|Greenwich Mean Time|GMT BST|
Europe/Helsinki|Helsinki|Finland|Eastern European Time|EET EEST|
Europe/Isle_of_Man|Isle of Man|Isle of Man|Greenwich Mean Time|GMT BST|
Europe/Jersey|Jersey|Jersey|Greenwich Mean Time|GMT BST|
Europe/Kaliningrad|Kaliningrad|Russia|Eastern European Time|EET|
Europe/Kirov|Kirov|Russia|Moscow Time|MSK|
Europe/Kyiv|Kyiv|Ukraine|Eastern European Time|EET EEST|Kiev
Europe/Lisbon|Lisbon|Portugal|Western European Time|WET WEST|
Europe/Ljubljana|Ljubljana|Slovenia|Central European Time|CET CEST|
Europe/Luxembourg|Luxembourg|Luxembourg|Central European Time|CET CEST|
Europe/Malta|Malta|Malta|Central European Time|CET CEST|
Europe/Mariehamn|Mariehamn|Åland Islands|Eastern European Time|EET EEST|
Europe/Minsk|Minsk|Belarus|||
Europe/Monaco|Monaco|Monaco|Central European Time|CET CEST|
Europe/Moscow|Moscow|Russia|Moscow Time|MSK|Saint Petersburg
Europe/Oslo|Oslo|Norway|Central European Time|CET CEST|
Europe/Podgorica|Podgorica|Montenegro|Central European Time|CET CEST|
Europe/Prague|Prague|Czechia|Central European Time|CET CEST|
Europe/Riga|Riga|Latvia|Eastern European Time|EET EEST|
Europe/Samara|Samara|Russia|||
Europe/San_Marino|San Marino|San Marino|Central European Time|CET CEST|
Europe/Sarajevo|Sarajevo|Bosnia & Herzegovina|Central European Time|CET CEST|
Europe/Saratov|Saratov|Russia|||
Europe/Simferopol|Simferopol|Ukraine|Moscow Time|MSK|
Europe/Skopje|Skopje|North Macedonia|Central European Time|CET CEST|
Europe/Sofia|Sofia|Bulgaria|Eastern European Time|EET EEST|
Europe/Stockholm|Stockholm|Sweden|Central European Time|CET CEST|
Europe/Tallinn|Tallinn|Estonia|Eastern European Time|EET EEST|
Europe/Tirane|Tirane|Albania|Central European Time|CET CEST|
Europe/Ulyanovsk|Ulyanovsk|Russia|||
Europe/Vaduz|Vaduz|Liechtenstein|Central European Time|CET CEST|
Europe/Vatican|Vatican|Vatican City|Central European Time|CET CEST|
Europe/Vienna|Vienna|Austria|Central European Time|CET CEST|
Europe/Vilnius|Vilnius|Lithuania|Eastern European Time|EET EEST|
Europe/Volgograd|Volgograd|Russia|Moscow Time|MSK|
Europe/Warsaw|Warsaw|Poland|Central European Time|CET CEST|
Europe/Zagreb|Zagreb|Croatia|Central European Time|CET CEST|
Europe/Zurich|Zurich|Switzerland|Central European Time|CET CEST|Geneva
Indian/Antananarivo|Antananarivo|Madagascar|East Africa Time|EAT|
Indian/Chagos|Chagos|British Indian Ocean Territory|||
Indian/Christmas|Christmas|Christmas Island|||
Indian/Cocos|Cocos|Cocos (Keeling) Islands|||
Indian/Comoro|Comoro|Comoros|East Africa Time|EAT|
Indian/Kerguelen|Kerguelen|French S. Terr.|||
Indian/Mahe|Mahe|Seychelles|||
Indian/Maldives|Maldives|Maldives|||
Indian/Mauritius|Mauritius|Mauritius|||
Indian/Mayotte|Mayotte|Mayotte|East Africa Time|EAT|
Indian/Reunion|Reunion|Réunion|||
Pacific/Apia|Apia|Samoa (western)|||
Pacific/Bougainville|Bougainville|Papua New Guinea|||
Pacific/Chatham|Chatham|New Zealand|||
Pacific/Chuuk|Chuuk|Micronesia|||
Pacific/Easter|Easter|Chile|||
Pacific/Efate|Efate|Vanuatu|||
Pacific/Fakaofo|Fakaofo|Tokelau|||
Pacific/Fiji|Fiji|Fiji|||
Pacific/Funafuti|Funafuti|Tuvalu|||
Pacific/Galapagos|Galapagos|Ecuador|||
Pacific/Gambier|Gambier|French Polynesia|||
Pacific/Guadalcanal|Guadalcanal|Solomon Islands|||
Pacific/Guam|Guam|Guam|||
Pacific/Kanton|Kanton|Kiribati|||
Pacific/Kiritimati|Kiritimati|Kiribati|||
Pacific/Kosrae|Kosrae|Micronesia|||
Pacific/Kwajalein|Kwajalein|Marshall Islands|||
Pacific/Majuro|Majuro|Marshall Islands|||
Pacific/Marquesas|Marquesas|French Polynesia|||
Pacific/Midway|Midway|US minor outlying islands|Samoa Time|SST|
Pacific/Nauru|Nauru|Nauru|||
Pacific/Niue|Niue|Niue|||
Pacific/Norfolk|Norfolk|Norfolk Island|||
Pacific/Noumea|Noumea|New Caledonia|||
Pacific/Pago_Pago|Pago Pago|Samoa (American)|Samoa Time|SST|
Pacific/Palau|Palau|Palau|||
Pacific/Pitcairn|Pitcairn|Pitcairn|||
Pacific/Pohnpei|Pohnpei|Micronesia|||
Pacific/Port_Moresby|Port Moresby|Papua New Guinea|||
Pacific/Rarotonga|Rarotonga|Cook Islands|||
Pacific/Saipan|Saipan|Northern Mariana Islands|||
Pacific/Tahiti|Tahiti|French Polynesia|||
Pacific/Tarawa|Tarawa|Kiribati|||
Pacific/Tongatapu|Tongatapu|Tonga|||
Pacific/Wake|Wake|US minor outlying islands|||
Pacific/Wallis|Wallis|Wallis & Futuna|||
`;
const old = `
Africa/Asmera>Africa/Nairobi
Africa/Timbuktu>Africa/Abidjan
America/Argentina/ComodRivadavia>America/Argentina/Catamarca
America/Atka>America/Adak
America/Buenos_Aires>America/Argentina/Buenos_Aires
America/Catamarca>America/Argentina/Catamarca
America/Coral_Harbour>America/Panama
America/Cordoba>America/Argentina/Cordoba
America/Ensenada>America/Tijuana
America/Fort_Wayne>America/Indiana/Indianapolis
America/Godthab>America/Nuuk
America/Indianapolis>America/Indiana/Indianapolis
America/Jujuy>America/Argentina/Jujuy
America/Knox_IN>America/Indiana/Knox
America/Louisville>America/Kentucky/Louisville
America/Mendoza>America/Argentina/Mendoza
America/Montreal>America/Toronto
America/Nipigon>America/Toronto
America/Pangnirtung>America/Iqaluit
America/Porto_Acre>America/Rio_Branco
America/Rainy_River>America/Winnipeg
America/Rosario>America/Argentina/Cordoba
America/Santa_Isabel>America/Tijuana
America/Shiprock>America/Denver
America/Thunder_Bay>America/Toronto
America/Virgin>America/Puerto_Rico
America/Yellowknife>America/Edmonton
Antarctica/South_Pole>Pacific/Auckland
Asia/Ashkhabad>Asia/Ashgabat
Asia/Calcutta>Asia/Kolkata
Asia/Choibalsan>Asia/Ulaanbaatar
Asia/Chongqing>Asia/Shanghai
Asia/Chungking>Asia/Shanghai
Asia/Dacca>Asia/Dhaka
Asia/Harbin>Asia/Shanghai
Asia/Istanbul>Europe/Istanbul
Asia/Kashgar>Asia/Urumqi
Asia/Katmandu>Asia/Kathmandu
Asia/Macao>Asia/Macau
Asia/Rangoon>Asia/Yangon
Asia/Saigon>Asia/Ho_Chi_Minh
Asia/Tel_Aviv>Asia/Jerusalem
Asia/Thimbu>Asia/Thimphu
Asia/Ujung_Pandang>Asia/Makassar
Asia/Ulan_Bator>Asia/Ulaanbaatar
Atlantic/Faeroe>Atlantic/Faroe
Atlantic/Jan_Mayen>Europe/Berlin
Australia/ACT>Australia/Sydney
Australia/Canberra>Australia/Sydney
Australia/Currie>Australia/Hobart
Australia/LHI>Australia/Lord_Howe
Australia/NSW>Australia/Sydney
Australia/North>Australia/Darwin
Australia/Queensland>Australia/Brisbane
Australia/South>Australia/Adelaide
Australia/Tasmania>Australia/Hobart
Australia/Victoria>Australia/Melbourne
Australia/West>Australia/Perth
Australia/Yancowinna>Australia/Broken_Hill
Brazil/Acre>America/Rio_Branco
Brazil/DeNoronha>America/Noronha
Brazil/East>America/Sao_Paulo
Brazil/West>America/Manaus
CET>Europe/Brussels
Canada/Atlantic>America/Halifax
Canada/Central>America/Winnipeg
Canada/Eastern>America/Toronto
Canada/Mountain>America/Edmonton
Canada/Newfoundland>America/St_Johns
Canada/Pacific>America/Vancouver
Canada/Saskatchewan>America/Regina
Canada/Yukon>America/Whitehorse
Chile/Continental>America/Santiago
Chile/EasterIsland>Pacific/Easter
Cuba>America/Havana
EET>Europe/Athens
EST>America/Panama
Egypt>Africa/Cairo
Eire>Europe/Dublin
Europe/Belfast>Europe/London
Europe/Kiev>Europe/Kyiv
Europe/Nicosia>Asia/Nicosia
Europe/Tiraspol>Europe/Chisinau
Europe/Uzhgorod>Europe/Kyiv
Europe/Zaporozhye>Europe/Kyiv
GB-Eire>Europe/London
GB>Europe/London
HST>Pacific/Honolulu
Hongkong>Asia/Hong_Kong
Iceland>Africa/Abidjan
Iran>Asia/Tehran
Israel>Asia/Jerusalem
Jamaica>America/Jamaica
Japan>Asia/Tokyo
Kwajalein>Pacific/Kwajalein
Libya>Africa/Tripoli
MET>Europe/Brussels
MST>America/Phoenix
Mexico/BajaNorte>America/Tijuana
Mexico/BajaSur>America/Mazatlan
Mexico/General>America/Mexico_City
NZ-CHAT>Pacific/Chatham
NZ>Pacific/Auckland
Navajo>America/Denver
PRC>Asia/Shanghai
Pacific/Enderbury>Pacific/Kanton
Pacific/Johnston>Pacific/Honolulu
Pacific/Ponape>Pacific/Guadalcanal
Pacific/Samoa>Pacific/Pago_Pago
Pacific/Truk>Pacific/Port_Moresby
Pacific/Yap>Pacific/Port_Moresby
Poland>Europe/Warsaw
Portugal>Europe/Lisbon
ROC>Asia/Taipei
ROK>Asia/Seoul
Singapore>Asia/Singapore
Turkey>Europe/Istanbul
US/Alaska>America/Anchorage
US/Aleutian>America/Adak
US/Arizona>America/Phoenix
US/Central>America/Chicago
US/East-Indiana>America/Indiana/Indianapolis
US/Eastern>America/New_York
US/Hawaii>Pacific/Honolulu
US/Indiana-Starke>America/Indiana/Knox
US/Michigan>America/Detroit
US/Mountain>America/Denver
US/Pacific>America/Los_Angeles
US/Samoa>Pacific/Pago_Pago
W-SU>Europe/Moscow
WET>Europe/Lisbon
`;
// end
  root.NexusZoneTable = { rows, old };
})(globalThis);
