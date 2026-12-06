#!/usr/bin/env python3
"""The store texts in Arabic and English, checked against each store's limits.

    python3 tool/store/listing.py   # writes build/store/out/store-listing.md
"""

import os
import sys

OUT = os.path.join(os.path.dirname(__file__), '..', '..', 'build', 'store', 'out', 'store-listing.md')

DESC_AR = """لمّة لعبة أسئلة ومسابقات بالمصري: تلعبها لوحدك كل يوم، أو تلمّ صحابك والعيلة وتلعبوا سوا.

لِمّ صحابك والعبوا سوا
• انت المذيع: اعمل لمّة، وكل واحد يجاوب من موبايله.
• شوف إجابات الكل واحكم بنفسك: صح ولا غلط.
• كل واحد يختار قيمة لإجابته، وسؤال الحسم في الآخر بيقلب الترتيب.
• اعزم صحابك بكود واحد أو لينك على واتساب.
• تحدّي واحد ضد واحد لايف.

تحدّي جديد كل يوم
• جرعة النهارده: مسابقة جديدة كل يوم.
• مهام يومية، وسلسلة أيام ما تتقطعش، ونور القطة معاك في كل خطوة.
• اكسب نقاط وارفع مستواك، واجمع شارات، ونافس في دوري كل أسبوع.

أشكال لعب كتير
• اكتب الإجابة، وهي بتتحسب أول ما تكتبها صح.
• اختيار من متعدد، وصح ولا غلط.
• دوّر على البلاد على كرة أرضية بتلفّها بإيدك.
• كلمات متقاطعة، ورتّب، وصنّف، ودوس على الصورة.
• أوضاع زي سباق سرعة، وحقل ألغام، والموت المفاجئ.

مواضيع على مزاجك
أفلام وإفيهات، أغاني، كورة، عواصم وأعلام وخرايط، تاريخ، أكل مصري، علوم وفضاء، أمثال، وأكتر. بالمصري والفصحى والإنجليزي.

اعمل أسئلتك بنفسك
اعمل باك أسئلة خاص بيك، والعبه مع صحابك في اللمّة.

على مزاجك
• شكلين: كلاسيك ووردي، وفاتح وغامق.
• العب من غير حساب، واعمل حساب وقت ما تحب.
• من غير إعلانات."""

DESC_EN = """Lamma is a trivia game in Egyptian Arabic: play a new quiz on your own every day, or gather your friends and family and play together.

Gather your friends
• You are the host: start a party and everyone answers from their own phone.
• See everyone's answer and judge it yourself: right or wrong.
• Each player picks a value for their answer, and the final question can turn the table around.
• Invite friends with one code or a WhatsApp link.
• Live one-on-one challenges.

A new challenge every day
• Today's dose: a fresh quiz every day.
• Daily missions, a streak to keep alive, and Nour the cat by your side.
• Earn points, level up, collect badges and compete in a weekly league.

Many ways to play
• Type the answer: it counts the moment you get it right.
• Multiple choice, and true or false.
• Find countries on a globe you spin with your finger.
• Crosswords, put-in-order, sort-it-out and tap-the-picture.
• Modes like Speed Run, Minefield and Sudden Death.

Topics you'll love
Films and famous lines, songs, football, capitals, flags and maps, history, Egyptian food, science and space, proverbs, and more. In Egyptian Arabic, Modern Standard Arabic and English.

Make your own questions
Build your own private pack and play it with your friends.

Your way
• Two looks: Classic and Blossom, in light and dark.
• Play without an account, and sign up whenever you like.
• No ads."""

SITE = 'https://lamma.archeticto.com'
PRIVACY = f'{SITE}/privacy'
SUPPORT = f'{SITE}/support'
TERMS = f'{SITE}/terms'
EMAIL = 'support@lamma.archeticto.com'

SHORT_AR = 'مسابقات بالمصري كل يوم، ولمّة صحاب تسألوا فيها وتحكموا وتراهنوا'
SHORT_EN = 'Daily trivia in Egyptian Arabic, and party nights where you host and judge'

# A limit of None is a link or an address: shown, not counted.
FIELDS = [
    # store, field, limit, unit, Arabic, English
    ('App Store', 'App Name', 30, 'chars', 'لمّة: لعبة أسئلة مع صحابك', 'Lamma: Trivia with Friends'),
    ('App Store', 'Subtitle', 30, 'chars', 'مسابقات ثقافية وتحدي كل يوم', 'Daily quizzes and party games'),
    ('App Store', 'Promotional Text', 170, 'chars',
     'جديد: لمّة الصحاب على ترابيزة واحدة! انت المذيع: تسأل، وتشوف إجابات الكل، وتحكم بنفسك. وسؤال الحسم بيقلب الترتيب لآخر لحظة.',
     'New: party night around one table! You host: ask, see everyone\'s answers and judge them yourself. The final question can change everything.'),
    ('App Store', 'Keywords', 100, 'bytes',
     'فوازير,ثقافة,معلومات,اختبار,عواصم,أعلام,أفلام,quiz,trivia',
     'quiz,arabic,egypt,party,game,family,geography,flags,capitals,movies,daily,challenge,host'),
    ('App Store', 'Description', 4000, 'chars', DESC_AR, DESC_EN),
    ('App Store', "What's New", 4000, 'chars',
     'أول نسخة من لمّة! مسابقة جديدة كل يوم، ولمّة الصحاب على ترابيزة واحدة، وأشكال لعب كتير. قولولنا رأيكم من صفحة الدعم.',
     'The first Lamma! A new quiz every day, party nights around one table, and many ways to play. Tell us what you think from the support page.'),
    ('App Store', 'Privacy Policy URL', None, '', PRIVACY, PRIVACY),
    ('App Store', 'Support URL', None, '', SUPPORT, SUPPORT),
    ('App Store', 'Marketing URL (optional)', None, '', SITE, SITE),
    ('Google Play', 'App Name', 30, 'chars', 'لمّة: لعبة أسئلة مع صحابك', 'Lamma: Trivia with Friends'),
    ('Google Play', 'Short Description', 80, 'chars', SHORT_AR, SHORT_EN),
    ('Google Play', 'Full Description', 4000, 'chars', DESC_AR, DESC_EN),
    ('Google Play', "What's New", 500, 'chars',
     'أول نسخة من لمّة! مسابقة جديدة كل يوم، ولمّة الصحاب على ترابيزة واحدة، وأشكال لعب كتير.',
     'The first Lamma! A new quiz every day, party nights around one table, and many ways to play.'),
    ('Google Play', 'Privacy Policy URL', None, '', PRIVACY, PRIVACY),
    ('Google Play', 'Support Email', None, '', EMAIL, EMAIL),
    ('Google Play', 'Website (optional)', None, '', SITE, SITE),
    # AppGallery wants the name the APK shows (android:label in AndroidManifest.xml).
    ('Huawei AppGallery', 'App Name', 30, 'chars', 'لمّة', 'Lamma'),
    ('Huawei AppGallery', 'Brief Introduction', 80, 'chars', SHORT_AR, SHORT_EN),
    ('Huawei AppGallery', 'Full Introduction', 8000, 'chars', DESC_AR, DESC_EN),
    ('Huawei AppGallery', 'New Features', 500, 'chars',
     'أول نسخة من لمّة! مسابقة جديدة كل يوم، ولمّة الصحاب على ترابيزة واحدة، وأشكال لعب كتير.',
     'The first Lamma! A new quiz every day, party nights around one table, and many ways to play.'),
    ('Huawei AppGallery', 'Privacy Policy URL', None, '', PRIVACY, PRIVACY),
    ('Huawei AppGallery', 'Support Information', None, '',
     f'{EMAIL}\n{SUPPORT}', f'{EMAIL}\n{SUPPORT}'),
]


def size(text, unit):
    return len(text.encode('utf-8')) if unit == 'bytes' else len(text)


def main():
    problems = []
    lines = ['# Lamma store listing texts', '',
             'Every text is checked against its store limit; the count is shown beside it.', '']
    store = None
    for s, field, limit, unit, ar, en in FIELDS:
        if s != store:
            store = s
            lines += [f'## {s}', '']
        if limit is None:
            lines += [f'### {field}', '', '```', ar, '```', '']
            continue
        for lang, text in (('Arabic (primary)', ar), ('English', en)):
            n = size(text, unit)
            if n > limit:
                problems.append(f'{s} {field} {lang}: {n} > {limit} {unit}')
            lines += [f'### {field} ({lang}): {n} / {limit} {unit}', '', '```', text, '```', '']
    if problems:
        sys.exit('\n'.join(problems))
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, 'w', encoding='utf-8') as f:
        f.write('\n'.join(lines))
    for s, field, limit, unit, ar, en in FIELDS:
        if limit and field not in ('Description', 'Full Description', 'Full Introduction'):
            print(f'{s:18} {field:20} ar {size(ar, unit):4}  en {size(en, unit):4}  / {limit} {unit}')
    print(f'description ar {len(DESC_AR)}  en {len(DESC_EN)} chars')


if __name__ == '__main__':
    main()
