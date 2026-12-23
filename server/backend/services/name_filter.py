"""A name that everyone reads on the Rome map (a client's own place): no insults, slurs, hate or contacts.

Most patterns match from the start of a word or as a whole word, so that ordinary names stay: «страхуй» and
«себе», Scunthorpe, Via Nazionale, spaghetti alla puttanesca, Negroni. The same words written with digits,
look-alike letters of the other alphabet, spaced out or with stretched letters are caught too.
"""
from __future__ import annotations

import re
import unicodedata

_ANYWHERE = r'fuck|fvck|motherf|hitler|swastika|гитлер|гітлер|свастик|[卐卍🖕]'

_FROM_WORD_START = (
    # українська, русский
    r'ху[йеєяюї]', r'п[иі]зд', r'бля[дт]', r'(?:за|на|вы|ви|по|у|от|від|пере|раз|роз|об|под|під)?(?:[еє]б[аиыуклнщ]|їб)',
    r'йоб', r'долбо[еє]б', r'педик(?!юр)', r'г[ао]ндон', r'муд(?:ак|ил|озв)', r'шлюх', r'шалав', r'залуп', r'дроч',
    r'г[оіа]вн', r'мраз[ьо]', r'сран', r'н[иі]гг(?:ер|а)', r'нацист',
    # English
    r'shit(?!ake)', r'bullshit', r'cunt', r'bitch', r'nigg(?:er|a)', r'faggot', r'whore', r'porn', r'asshole', r'arsehole',
    r'dildo', r'blowjob', r'wank', r'cocksuck', r'rapist', r'pa?edophil',
    # italiano
    r'vaffa', r'affancul', r'fanculo', r'coglion',
    # Deutsch
    r'schei[sß]', r'fotze', r'hurensohn', r'wichser', r'arschloch', r'schlampe', r'missgeburt',
)

_WHOLE_WORD = (
    r'бля', r'еб', r'сук(?:а|и|ой|ин\w*)', r'сучк\w*', r'сучар\w*', r'курв(?:а|и|о|у|ой)', r'(?:на)?хер(?:ня|ов\w*)?',
    r'п[иі]д[оа]р(?:а|у|ы|и|і|ов|ів|ас\w*)?', r'жид(?:ы|и|ов|ів|овк\w*)?',
    r'fag', r'slut(?:s|ty)?', r'pussy', r'penis', r'vagina', r'twat', r'retard', r'nazis?', r'kkk', r'xxx',
    r'cazz(?:o|i|ata|ate|one|oni)', r'stronz(?:o|a|i|e|ata)', r'puttan(?:a|e|ata)', r'merd(?:a|e|oso|osa)', r'culo',
    r'figa', r'fica', r'froci[oa]?', r'ricchion[ei]', r'minchi(?:a|one)', r'zoccola', r'troie', r'porcodio', r'diocane',
)

_PHRASE = r'porc[oa]\W*(?:dio|madonna)\b|\bdio\W*(?:cane|porco)\b|sieg\W*heil|\b1488\b'

_CONTACT = (r'://|www\.|t\.me/|[\w.+-]+@[\w-]+\.\w+|(?<!\w)@\w{3,}|'
            r'(?<![\w.])[\w-]{2,}\.(?:com|net|org|info|biz|xyz|online|site|shop|ru|ua|io|me)(?!\w)|'
            r'(?:\d[\s().+-]*){7,}')

_BAD_WORD = re.compile('^(?:' + '|'.join(_FROM_WORD_START) + r')|^(?:' + '|'.join(_WHOLE_WORD) + r')$')

_LEET = str.maketrans('013457@$', 'oieastas')
_TO_CYRILLIC = str.maketrans('aeopcxyiktmhbun0364', 'аеорсхуіктмнвипозбч')
_TO_LATIN = str.maketrans('аеорсхуік', 'aeopcxyik')


def _clean(text: str) -> str:
    s = unicodedata.normalize('NFKC', text).casefold().replace('ё', 'е')
    out = []
    for ch in s:
        if unicodedata.category(ch) in ('Mn', 'Cf'):          # stress marks, zero-width joiners
            continue
        base = unicodedata.normalize('NFD', ch)[0]
        out.append(base if 'a' <= base <= 'z' else ch)        # é → e, while й and ї stay themselves
    return ''.join(out)


def _variants(word: str) -> set[str]:
    cyr = bool(re.search('[Ѐ-ӿ]', word))
    lat = bool(re.search('[a-z]', word))
    forms = {word}
    if lat and not cyr:
        forms.add(word.translate(_LEET))
    if cyr:
        forms.add(word.translate(_TO_CYRILLIC))
    if cyr and lat:
        forms.add(word.translate(_TO_LATIN).translate(_LEET))
    for f in list(forms):                                      # fuuuck, сууука
        forms.add(re.sub(r'(.)\1{2,}', r'\1', f))
        forms.add(re.sub(r'(.)\1{2,}', r'\1\1', f))
    return forms


def _words(s: str) -> list[str]:
    words = re.findall(r'(?:[^\W_]|[@$])+', s)
    spaced, run = [], ''
    for w in words + ['']:                                     # «f u c k», «х.у.й»
        if len(w) == 1:
            run += w
            continue
        if len(run) >= 3:
            spaced.append(run)
        run = ''
    return words + spaced


def allowed(name: str) -> bool:
    s = _clean(name)
    if re.search(_CONTACT, s) or re.search(_ANYWHERE, s) or re.search(_PHRASE, s):
        return False
    for word in _words(s):
        for form in _variants(word):
            if _BAD_WORD.search(form) or re.search(_ANYWHERE, form):
                return False
    return True
