// Shared by every signed-in screen: texts, types, contexts, the API client, formatters and the card picture.
import React, { createContext, useContext, useEffect, useRef, useState } from 'react';
import { initialLandingLang, saveLandingLang, type LandingLang } from './landingLang';
import { tr } from './appI18n';
import markSvg from './assets/mark.svg?raw';


// ─── Design tokens ────────────────────────────────────────────
// Champagne-platinum palette — muted, private-banking feel
export const gold        = '#FFD400';
// Apple dark system palette: black canvas, #171614 tiles, no hairlines on tiles.
export const bg = {
  card:   '#171614',
  card2:  '#12110f',
  border: 'rgba(220,193,149,0.14)',
  hover:  '#242220',
};
export const text = {
  primary:   '#f5f5f7',
  secondary: '#e8e8ed',
  muted:     '#8e8e93',
  dim:       '#5c5c61',
  gold:      gold,
};
export const fontFamily = "-apple-system, BlinkMacSystemFont, 'SF Pro Text', 'SF Pro Display', 'Onest', 'Segoe UI', Roboto, sans-serif";

// ─── Type scale helpers ───────────────────────────────────────
export const DISPLAY = '"Jost", "Futura", -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif';
export const T = {
  /** 36px display — balance hero */
  hero:    { fontFamily: DISPLAY, fontSize: 40, fontWeight: 400, letterSpacing: -0.6, lineHeight: 1.08 } as React.CSSProperties,
  /** 28px screen title */
  h1:      { fontFamily: DISPLAY, fontSize: 36, fontWeight: 500, letterSpacing: -0.3, lineHeight: 1.12 } as React.CSSProperties,
  /** 22px section heading */
  h2:      { fontFamily: DISPLAY, fontSize: 25, fontWeight: 500, letterSpacing: -0.2, lineHeight: 1.2 } as React.CSSProperties,
  /** 17px card/panel title */
  h3:      { fontFamily: DISPLAY, fontSize: 20, fontWeight: 500, letterSpacing: 0, lineHeight: 1.25 } as React.CSSProperties,
  /** 15px body large */
  bodyLg:  { fontSize: 17, fontWeight: 400, lineHeight: 1.45, letterSpacing: -0.2 } as React.CSSProperties,
  /** 14px body default */
  body:    { fontSize: 15, fontWeight: 400, lineHeight: 1.45, letterSpacing: -0.1 } as React.CSSProperties,
  /** 13px small */
  sm:      { fontSize: 13, fontWeight: 400, lineHeight: 1.45 } as React.CSSProperties,
  /** 11px caption — uppercase labels */
  caption: { fontSize: 13, fontWeight: 600, lineHeight: 1.25 } as React.CSSProperties,
  /** tabular numbers */
  num:     { fontFeatureSettings: '"tnum" 1, "kern" 1' } as React.CSSProperties,
};

// ─── Layout context ───────────────────────────────────────────
export const LayoutCtx = createContext<'mobile' | 'desktop'>('mobile');
export const useLayout = () => useContext(LayoutCtx);

// ─── App context (logout + navigation + toast + user + data) ─
export type TabKey = 'overview' | 'operations' | 'cards' | 'finance' | 'market' | 'profile' | 'transfer';
export type TransferMode = 'topup' | 'by_card' | 'by_account';
export interface UserInfo { id: number; full_name: string; phone: string; email: string; bank_account_number?: string; }
export interface AccountInfo { id: number; account_number: string; balance: number; currency?: string; }
export interface TxItem { id: number; tx_type: string; direction: 'in' | 'out' | string; amount: number; description: string; created_at: string; related_account?: string | null; note?: string | null; }
export interface CardInfo { id: number; masked_number?: string; expiry_display?: string; card_type?: string; design?: string; status?: string; holder_name?: string; display_balance?: number; is_primary?: boolean; }
export interface AppCtxType {
  logout: () => void; goTo: (tab: TabKey, sub?: string) => void; sub: string; toast: (msg: string) => void;
  user: UserInfo | null; account: AccountInfo | null;
  transactions: TxItem[]; cards: CardInfo[]; refreshDashboard: () => void;
  openTransfer: (mode: TransferMode) => void;
  tabBarHidden: boolean; setTabBarHidden: (hidden: boolean) => void;
}
export const AppCtx = createContext<AppCtxType>({
  logout: () => {},
  goTo: () => {},
  sub: '',
  toast: () => {},
  user: null,
  account: null,
  transactions: [],
  cards: [],
  refreshDashboard: () => {},
  openTransfer: () => {},
  tabBarHidden: false,
  setTabBarHidden: () => {},
});
export const useApp = () => useContext(AppCtx);

export interface PreferencesCtxType {
  profilePhoto: string;
  setProfilePhotoValue: (value: string) => void;
  lang: AppLang;
  setLang: (lang: AppLang) => void;
  t: (key: TranslationKey) => string;
}

export const PreferencesCtx = createContext<PreferencesCtxType>({
  profilePhoto: '',
  setProfilePhotoValue: () => {},
  lang: 'uk',
  setLang: () => {},
  t: (key: TranslationKey) => translations.uk[key],
});
export const usePreferences = () => useContext(PreferencesCtx);

export type ApiNotification = {
  id: number;
  title: string;
  body: string;
  icon: string;
  type: string;
  is_read: boolean;
  created_at: string;
};

export type Achievement = { id: string; title: string; desc: string; icon: string; done: boolean };

export type ApiAnalyticsByType = {
  tx_type: string;
  direction: string;
  total: number;
  cnt?: number;
};

export type ApiAnalytics = {
  current_month?: {
    total_in?: number;
    total_out?: number;
    tx_count?: number;
  };
  prev_month?: {
    total_in?: number;
    total_out?: number;
    tx_count?: number;
  };
  by_type?: ApiAnalyticsByType[];
  monthly?: { month: string; total_in: number; total_out: number }[];
};

export interface BankDataCtxType {
  loading: boolean;
  refreshing: boolean;
  error: string;
  analytics: ApiAnalytics | null;
  refresh: () => Promise<void>;
}

export const BankDataCtx = createContext<BankDataCtxType>({ loading: true, refreshing: false, error: '', analytics: null, refresh: async () => {} });
export const useBankData = () => useContext(BankDataCtx);

export const API_BASE = (typeof window !== 'undefined' && (window as { ARMY_BANK_BASE?: string }).ARMY_BANK_BASE) || '';

export function localeForLang(lang: AppLang): string {
  return lang === 'en' ? 'en-US'
    : lang === 'it' ? 'it-IT'
    : lang === 'de' ? 'de-DE'
    : lang === 'ru' ? 'ru-RU'
    : 'uk-UA';
}

export function apiUrl(url: string): string {
  return (url.startsWith('http') || url.startsWith('//')) ? url : `${API_BASE}${url}`;
}

export function initials(fullName?: string | null): string {
  const parts = String(fullName || '').trim().split(/\s+/).filter(Boolean);
  if (!parts.length) return 'AB';
  return (parts[0].charAt(0) + (parts[1]?.charAt(0) || '')).toUpperCase();
}

export const CARD_INDEX_STORAGE_KEY = 'army_bank_selected_card_idx';
export const PROFILE_PHOTO_STORAGE_KEY = 'army_bank_profile_photo';
export const ACTIVE_TAB_STORAGE_KEY = 'army_bank_active_tab';
export const APP_CONTINUATION_STORAGE_KEY = 'army_bank_recently_active';

// The same five languages as the landing, and the same saved choice (landingLang.ts).
export type AppLang = LandingLang;

export const translations = {
  uk: {
    user_fallback: 'Користувач',
    greeting_morning: 'Доброго ранку',
    greeting_day: 'Добрий день',
    greeting_evening: 'Доброго вечора',
    greeting_night: 'Доброї ночі',
    tabs_overview: 'Огляд',
    tabs_operations: 'Операції',
    tabs_cards: 'Картки',
    tabs_market: 'Магазин',
    tabs_profile: 'Профіль',
    quick_topup: 'Поповнити',
    quick_by_card: 'На картку',
    quick_by_account: 'За рахунком',
    quick_market: 'Магазин',
    balance_total: 'Загальний баланс',
    cards_mine: 'Мої картки',
    all: 'Усі',
    quick_actions: 'Швидкі дії',
    recent_activity: 'Остання активність',
    history: 'Історія',
    no_transactions_yet: 'Транзакцій ще немає',
    topup_or_transfer: 'Поповніть рахунок або зробіть переказ',
    profile_verified: 'Верифікований',
    profile_name: 'Ім\'я',
    profile_phone: 'Телефон',
    profile_email: 'Email',
    profile_account: 'Рахунок',
    profile_security: 'Безпека',
    profile_password: 'Пароль',
    profile_change_photo: 'Змінити фото',
    profile_add_photo: 'Додати фото',
    profile_remove_photo: 'Видалити',
    profile_change_password: 'Змінити пароль',
    profile_current_password: 'Поточний пароль',
    profile_new_password: 'Новий пароль',
    profile_save: 'Зберегти',
    profile_logout: 'Вийти з акаунту',
    settings_language: 'Мова',
    settings_language_sub: 'Інтерфейс застосунку',
    settings_notifications: 'Сповіщення',
    settings_notif_tx: 'Транзакції',
    settings_notif_security: 'Безпека',
    settings_notif_promo: 'Акції та пропозиції',
    settings_limits: 'Бюджетні ліміти',
    settings_limits_sub: 'Місячний ліміт витрат за категорією',
    settings_limit_add: 'Додати ліміт',
    settings_limit_spent: 'витрачено',
    settings_limit_of: 'з',
    settings_pin: 'PIN-код',
    settings_pin_sub: 'Для підтвердження операцій',
    settings_pin_set: 'Встановити PIN',
    settings_pin_change: 'Змінити PIN',
    settings_pin_clear: 'Видалити PIN',
    settings_pin_active: 'PIN встановлено',
    settings_app_info: 'Про застосунок',
    settings_version: 'Версія',
    settings_api_status: 'Статус API',
    settings_support: 'Підтримка',
    dep_title: 'Депозити',
    dep_open: 'Відкрити депозит',
    dep_amount: 'Сума депозиту',
    dep_term: 'Строк',
    dep_rate: 'Ставка',
    dep_monthly: 'міс.',
    dep_interest: 'Нарахування',
    dep_maturity: 'Дата закінчення',
    dep_days_left: 'днів залишилось',
    dep_auto_renew: 'Авто-пролонгація',
    dep_close: 'Закрити депозит',
    dep_close_early: 'Дострокове закриття (без відсотків)',
    dep_status_active: 'Активний',
    dep_status_matured: 'Завершено',
    dep_status_closed: 'Закрито',
    dep_status_early: 'Закрито достроково',
    dep_no_items: 'У вас немає активних депозитів',
    dep_min_amount: 'Мінімальна сума — 500 TAX',
    dep_accrued: 'Нараховано',
    dep_total_payout: 'До виплати',
    lang_uk: 'Українська',
    lang_en: 'English',
    lang_it: 'Italiano',
    lang_de: 'Deutsch',
    lang_ru: 'Русский',
    personal_cabinet: 'Особистий кабінет',
    face_id_unavailable: 'Недоступно на цьому пристрої',
    push_notifications: 'Push-сповіщення',
    unavailable: 'Недоступно',
    no_change: 'Без змін',
    new_cash_flow: 'Новий рух коштів',
    no_dynamics: 'Без динаміки',
    receipt_opened: 'Чек відкрито',
    request_error: 'Помилка запиту.',
    transfer_topup_title: 'Поповнити рахунок',
    transfer_by_card_title: 'Переказ на картку',
    transfer_by_account_title: 'Переказ за рахунком',
    transfer_card_number: 'Номер картки',
    transfer_account_number: 'Номер рахунку',
    transfer_optional_desc: 'Опис (опційно)',
    transfer_comment: 'Коментар',
    amount_label: 'Сума (TAX)',
    enter_amount: 'Вкажіть суму',
    enter_recipient: 'Вкажіть отримувача',
    session_expired: 'Сесія завершилась. Увійдіть повторно.',
    operation_error: 'Помилка операції',
    topup_success: 'Рахунок поповнено на',
    transfer_success: 'Переказ виконано на',
    cards_not_issued: 'Картки ще не випущено',
    cards_issue_hint: 'Перейдіть у розділ «Картки», щоб випустити першу картку.',
    open_cards: 'Відкрити картки',
    spending_this_month: 'Витрати цього місяця',
    insufficient_spend_data: 'Недостатньо даних для розподілу витрат.',
    spend_transfer: 'Перекази',
    spend_food: 'Їжа',
    spend_transport: 'Транспорт',
    spend_utility: 'Комунальні',
    spend_shopping: 'Покупки',
    spend_subscription: 'Підписки',
    cards_title: 'Мої картки',
    card_not_found: 'Картку не знайдено.',
    pin_change_error: 'Помилка зміни PIN',
    pin_saved: 'PIN картки змінено',
    card_blocked: 'Картку заморожено',
    card_unblocked: 'Картку розморожено',
    card_closed: 'Картку закрито',
    card_active_status: 'Активна',
    card_frozen_status: 'Заморожена',
    card_design_error: 'Помилка дизайну картки',
    card_details: 'Деталі',
    account_label: 'Рахунок',
    new_pin_4_digits: 'Новий PIN (4 цифри)',
    saving: 'Збереження…',
    save_pin: 'Зберегти PIN',
    operations_title: 'Операції',
    download_csv: 'Завантажити CSV',
    search_transactions: 'Пошук транзакцій...',
    nothing_found_for: 'Нічого не знайдено за',
    download_receipt: 'Завантажити чек',
    receipt_download_error: 'Помилка завантаження чека',
    download_error: 'Помилка завантаження',
    export_error: 'Помилка експорту',
    statement_error: 'Помилка виписки',
    face_id_on: 'Face ID увімкнено',
    face_id_off: 'Face ID вимкнено',
    password_changed: 'Пароль змінено успішно',
    pick_image: 'Оберіть зображення',
    photo_too_large: 'Фото завелике (до 3MB)',
    photo_read_error: 'Не вдалося прочитати фото',
    photo_updated: 'Фото профілю оновлено',
    photo_upload_error: 'Не вдалося завантажити фото',
    photo_removed: 'Фото видалено',
    profile_photo_alt: 'Фото профілю',
    market_out_of_stock: 'Немає в наявності',
    add_to_cart: 'Додати до кошика',
    cart_title: 'Кошик',
    delivery_title: 'Доставка',
    cart_empty: 'Кошик порожній',
    added_to_cart: 'додано до кошика',
    checkout_success: 'Замовлення оформлено!',
    checkout_error: 'Помилка оформлення',
    orders_tab: 'Замовлення',
    invoices_tab: 'Інвойси',
    market_title: 'Магазин',
    loading: 'Завантаження…',
    market_empty: 'Магазин порожній',
    try_another_query: 'Спробуй інший запит',
    no_results: 'Нічого не знайдено',
    products_not_added: 'Товари ще не додано.',
    orders_empty: 'Замовлень ще немає',
    invoices_empty: 'Інвойсів ще немає',
    invoices_after_orders: 'Інвойси з\'являться після оформлення замовлень.',
    invoice_label: 'Інвойс',
    order_label: 'Замовлення',
    login_tab: 'Вхід',
    register_tab: 'Реєстрація',
    wait_processing: 'Обробка…',
    login_with_face_id: 'Увійти з Face ID',
    full_name_label: 'Повне ім\'я',
    email_label: 'Email',
    phone_or_email: 'Телефон або Email',
    phone_or_email_placeholder: 'Телефон або email',
    password_label: 'Пароль',
    forgot_password: 'Забули пароль?',
    confirm_password: 'Підтвердити пароль',
    repeat_password: 'Повторіть пароль',
    sign_in: 'Увійти',
    create_account: 'Створити акаунт',
    issue_card: 'Випустити',
    creating: 'Створення...',
    invalid_credentials: 'Невірні дані',
    registration_error: 'Помилка реєстрації',
    verification_error: 'Помилка верифікації',
    face_id_error: 'Помилка Face ID',
    loading_data: 'Завантаження даних...',
    change_pin: 'Змінити PIN',
    choose_card_design: 'Оберіть дизайн картки',
    issue_new_card: 'Випуск нової картки',
    applying: 'Застосування…',
    apply_design: 'Застосувати дизайн',
    issue_card_full: 'Випустити картку',
    face_id_transfer_sub: 'Вхід та підтвердження переказів',
    in_stock: 'Є в наявності',
    next_delivery: 'Далі → Доставка',
    cart_items_count: 'товарів',
    total_label: 'Разом',
    recipient_label: 'Отримувач',
    delivery_phone: 'Телефон',
    delivery_address: 'Адреса доставки',
    pay_total: 'До оплати',
    place_order: 'Оформити замовлення',
    checkout_processing: 'Оформлення…',
    catalog_tab: 'Каталог',
    product_search: 'Пошук товарів…',
    catalog_first_order_hint: 'Оформіть перше замовлення в каталозі.',
    receipt_short: 'Чек',
    last_items: 'Останніх',
    card_physical: 'Фізична',
    card_virtual: 'Віртуальна',
    card_valid_until: 'до',
    card_design_label: 'Дизайн',
    change_label: 'Змінити',
    account_activity_month: 'Активність рахунку за місяць',
    operations_short: 'оп.',
    spent_label: 'витрат',
    account_balance_label: 'Баланс рахунку',
    design_action: 'Дизайн',
    freeze_card: 'Заморозити',
    unfreeze_card: 'Розморозити',
    close_card: 'Закрити',
    error_boundary_title: 'Щось пішло не так',
    error_boundary_refresh: 'Оновити сторінку',
    analytics_prev_month_suffix: 'до минулого місяця',
    api_health_temporarily_unavailable: 'API тимчасово недоступне. Спробуйте через кілька секунд.',
    api_health_status_unavailable: 'API статус недоступний.',
    api_health_no_connection: 'Немає зʼєднання з API. Перевірте мережу або спробуйте пізніше.',
    design_subtitle_gold: 'TaxTech',
    design_subtitle_forest: 'Глибокий зелений',
    design_subtitle_slate: 'Світлий металік',
    design_subtitle_dark: 'Темний мінімал',
    design_subtitle_florence: 'Купол і старе місто',
    design_subtitle_venice: 'Канали та площа',
    design_subtitle_tuscany_hills: 'Тосканські поля',
    design_subtitle_tuscany_villa: 'Теплий пейзаж',
    today_label: 'Сьогодні',
    yesterday_label: 'Вчора',
    no_new_notifications: 'Нових сповіщень немає',
    demo_pin_unavailable: 'Демо-режим: зміна PIN недоступна',
    demo_api_unavailable: 'Демо-режим: API не підключено',
    no_card_for_design_change: 'Немає картки для зміни дизайну',
    card_design_update_failed: 'Не вдалося оновити дизайн',
    card_design_updated: 'Дизайн картки оновлено',
    card_issue_failed: 'Не вдалося випустити картку',
    new_card_issued: 'Нову картку випущено',
    card_short_label: 'Картка',
    confirm_pin: 'Підтвердити PIN',
    pin_mismatch: 'PIN-коди не збігаються',
    choose_style_then_issue: 'Оберіть стиль, потім випустіть віртуальну картку',
    selected_label: 'Обрано',
    cancel_label: 'Скасувати',
    period_week_short: 'Т',
    period_month_short: 'М',
    period_year_short: 'Р',
    statement_pdf: 'Виписка PDF',
    copy_success: 'Скопійовано',
    copy_failed: 'Не вдалось скопіювати',
    last_items_badge: 'ОСТАННІ',
    shipping_name_placeholder: 'Прізвище Ім\'я По-батькові',
    shipping_address_placeholder: 'м. Київ, вул. Хрещатик 1, кв. 5',
    order_items_suffix: 'поз.',
    due_prefix: 'до',
    passwords_do_not_match: 'Паролі не збігаються',
    forgot_password_contact_support: 'Зверніться до підтримки для відновлення пароля',
    full_name_placeholder: 'Іван Петренко',
    data_load_failed: 'Не вдалося завантажити дані.',
    active_cards_metric: 'Активні картки',
    cardholder_label: 'Cardholder',
    valid_label: 'Valid',
    transfer_placeholder_card: '4721 •••• •••• ••••',
    transfer_placeholder_account: 'AB-100011',
    filter_all: 'Всі',
    filter_income: 'Надходження',
    filter_outcome: 'Витрати',
    notifications_center: 'Сповіщення',
    balance_history_title: 'Динаміка балансу',
    achievements_title: 'Досягнення',
    achievements_progress: 'виконано',
    insights_title: 'Аналітика',
    tx_note_label: 'Нотатка',
    tx_note_placeholder: 'Додати нотатку...',
    tx_note_saved: 'Нотатку збережено',
    top_recipients_title: 'Часті отримувачі',
    mark_all_read: 'Прочитати всі',
    sent_label: 'переказів',
    sort_newest: 'Нові',
    sort_oldest: 'Старі',
    sort_amount: 'Сума',
    dk_search: 'Пошук і команди',
    dk_search_ph: 'Знайти сторінку, дію чи операцію…',
    dk_group_go: 'Перейти',
    dk_group_actions: 'Дії',
    dk_group_tx: 'Операції',
    dk_no_results: 'Нічого не знайдено',
    dk_collapse: 'Згорнути меню',
    dk_expand: 'Розгорнути меню',
    dk_copy_account: 'Скопіювати номер рахунку',
    dk_copied: 'Номер рахунку скопійовано',
    dk_days_short: 'д',
    dk_this_month: 'за місяць',
    dk_hide_balance: 'Сховати баланс',
    dk_show_balance: 'Показати баланс',
    dk_total: 'Разом',
    dk_to_navigate: 'навігація',
    dk_to_open: 'відкрити',
    dk_to_close: 'закрити',
    dk_menu: 'Меню',
    dk_history_chart: 'Динаміка балансу',
    dk_open: 'Відкрити',
    dk_cat_payment: 'Оплати',
    dk_cat_savings: 'Накопичення',
    dk_cat_marketplace: 'Магазин',
    dk_cat_marketplace_invoice: 'Рахунки магазину',
    dk_cat_donation: 'Донати',
    dk_cat_credit: 'Кредити',
    dk_cat_topup: 'Поповнення',
    dk_cat_other: 'Інше',
    dk_login_title: 'Навчальний банк для віртуальних фінансів',
    dk_login_p1: 'Картки, перекази й депозити — на токенах TAX',
    dk_login_p2: 'Антифрод і 3-D Secure, як у справжньому банку',
    dk_login_p3: 'Жодних реальних грошей: усе для навчання й досліджень',
  },
  en: {
    user_fallback: 'User',
    greeting_morning: 'Good morning',
    greeting_day: 'Good afternoon',
    greeting_evening: 'Good evening',
    greeting_night: 'Good night',
    tabs_overview: 'Overview',
    tabs_operations: 'Activity',
    tabs_cards: 'Cards',
    tabs_market: 'Store',
    tabs_profile: 'Profile',
    quick_topup: 'Top up',
    quick_by_card: 'To card',
    quick_by_account: 'By account',
    quick_market: 'Store',
    balance_total: 'Total balance',
    cards_mine: 'My cards',
    all: 'All',
    quick_actions: 'Quick actions',
    recent_activity: 'Recent activity',
    history: 'History',
    no_transactions_yet: 'No transactions yet',
    topup_or_transfer: 'Top up your account or make a transfer',
    profile_verified: 'Verified',
    profile_name: 'Name',
    profile_phone: 'Phone',
    profile_email: 'Email',
    profile_account: 'Account',
    profile_security: 'Security',
    profile_password: 'Password',
    profile_change_photo: 'Change photo',
    profile_add_photo: 'Add photo',
    profile_remove_photo: 'Remove',
    profile_change_password: 'Change password',
    profile_current_password: 'Current password',
    profile_new_password: 'New password',
    profile_save: 'Save',
    profile_logout: 'Sign out',
    settings_language: 'Language',
    settings_language_sub: 'App interface',
    settings_notifications: 'Notifications',
    settings_notif_tx: 'Transactions',
    settings_notif_security: 'Security',
    settings_notif_promo: 'Offers & Promotions',
    settings_limits: 'Budget Limits',
    settings_limits_sub: 'Monthly spending limit by category',
    settings_limit_add: 'Add limit',
    settings_limit_spent: 'spent',
    settings_limit_of: 'of',
    settings_pin: 'PIN code',
    settings_pin_sub: 'To confirm operations',
    settings_pin_set: 'Set PIN',
    settings_pin_change: 'Change PIN',
    settings_pin_clear: 'Remove PIN',
    settings_pin_active: 'PIN is set',
    settings_app_info: 'About',
    settings_version: 'Version',
    settings_api_status: 'API Status',
    settings_support: 'Support',
    dep_title: 'Deposits',
    dep_open: 'Open deposit',
    dep_amount: 'Deposit amount',
    dep_term: 'Term',
    dep_rate: 'Rate',
    dep_monthly: 'mo.',
    dep_interest: 'Interest',
    dep_maturity: 'Maturity date',
    dep_days_left: 'days left',
    dep_auto_renew: 'Auto-renew',
    dep_close: 'Close deposit',
    dep_close_early: 'Early withdrawal (no interest)',
    dep_status_active: 'Active',
    dep_status_matured: 'Matured',
    dep_status_closed: 'Closed',
    dep_status_early: 'Early closed',
    dep_no_items: 'No active deposits',
    dep_min_amount: 'Minimum — 500 TAX',
    dep_accrued: 'Accrued',
    dep_total_payout: 'Total payout',
    lang_uk: 'Ukrainian',
    lang_en: 'English',
    lang_it: 'Italian',
    lang_de: 'German',
    lang_ru: 'Russian',
    personal_cabinet: 'Personal banking',
    face_id_unavailable: 'Unavailable on this device',
    push_notifications: 'Push notifications',
    unavailable: 'Unavailable',
    no_change: 'No change',
    new_cash_flow: 'New cash flow',
    no_dynamics: 'No dynamics',
    receipt_opened: 'Receipt opened',
    request_error: 'Request error.',
    transfer_topup_title: 'Top up account',
    transfer_by_card_title: 'Transfer to card',
    transfer_by_account_title: 'Transfer by account',
    transfer_card_number: 'Card number',
    transfer_account_number: 'Account number',
    transfer_optional_desc: 'Description (optional)',
    transfer_comment: 'Comment',
    amount_label: 'Amount (TAX)',
    enter_amount: 'Enter amount',
    enter_recipient: 'Enter recipient',
    session_expired: 'Session expired. Sign in again.',
    operation_error: 'Operation error',
    topup_success: 'Account topped up by',
    transfer_success: 'Transfer completed for',
    cards_not_issued: 'No cards issued yet',
    cards_issue_hint: 'Go to the Cards section to issue your first card.',
    open_cards: 'Open cards',
    spending_this_month: 'Spending this month',
    insufficient_spend_data: 'Not enough data to break down spending.',
    spend_transfer: 'Transfers',
    spend_food: 'Food',
    spend_transport: 'Transport',
    spend_utility: 'Utilities',
    spend_shopping: 'Shopping',
    spend_subscription: 'Subscriptions',
    cards_title: 'My cards',
    card_not_found: 'Card not found.',
    pin_change_error: 'PIN change error',
    pin_saved: 'Card PIN updated',
    card_blocked: 'Card frozen',
    card_unblocked: 'Card unfrozen',
    card_closed: 'Card closed',
    card_active_status: 'Active',
    card_frozen_status: 'Frozen',
    card_design_error: 'Card design error',
    card_details: 'Details',
    account_label: 'Account',
    new_pin_4_digits: 'New PIN (4 digits)',
    saving: 'Saving…',
    save_pin: 'Save PIN',
    operations_title: 'Operations',
    download_csv: 'Download CSV',
    search_transactions: 'Search transactions...',
    nothing_found_for: 'Nothing found for',
    download_receipt: 'Download receipt',
    receipt_download_error: 'Receipt download error',
    download_error: 'Download error',
    export_error: 'Export error',
    statement_error: 'Statement error',
    face_id_on: 'Face ID enabled',
    face_id_off: 'Face ID disabled',
    password_changed: 'Password changed successfully',
    pick_image: 'Choose an image',
    photo_too_large: 'Photo is too large (up to 3MB)',
    photo_read_error: 'Could not read photo',
    photo_updated: 'Profile photo updated',
    photo_upload_error: 'Could not upload photo',
    photo_removed: 'Photo removed',
    profile_photo_alt: 'Profile photo',
    market_out_of_stock: 'Out of stock',
    add_to_cart: 'Add to cart',
    cart_title: 'Cart',
    delivery_title: 'Delivery',
    cart_empty: 'Cart is empty',
    added_to_cart: 'added to cart',
    checkout_success: 'Order placed!',
    checkout_error: 'Checkout error',
    orders_tab: 'Orders',
    invoices_tab: 'Invoices',
    market_title: 'Store',
    loading: 'Loading…',
    market_empty: 'Store is empty',
    try_another_query: 'Try another query',
    no_results: 'Nothing found',
    products_not_added: 'Products have not been added yet.',
    orders_empty: 'No orders yet',
    invoices_empty: 'No invoices yet',
    invoices_after_orders: 'Invoices will appear after orders are placed.',
    invoice_label: 'Invoice',
    order_label: 'Order',
    login_tab: 'Sign in',
    register_tab: 'Register',
    wait_processing: 'Processing…',
    login_with_face_id: 'Sign in with Face ID',
    full_name_label: 'Full name',
    email_label: 'Email',
    phone_or_email: 'Phone or Email',
    phone_or_email_placeholder: 'Phone or email',
    password_label: 'Password',
    forgot_password: 'Forgot password?',
    confirm_password: 'Confirm password',
    repeat_password: 'Repeat password',
    sign_in: 'Sign in',
    create_account: 'Create account',
    issue_card: 'Issue card',
    creating: 'Creating...',
    invalid_credentials: 'Invalid credentials',
    registration_error: 'Registration error',
    verification_error: 'Verification error',
    face_id_error: 'Face ID error',
    loading_data: 'Loading data...',
    change_pin: 'Change PIN',
    choose_card_design: 'Choose card design',
    issue_new_card: 'Issue new card',
    applying: 'Applying…',
    apply_design: 'Apply design',
    issue_card_full: 'Issue card',
    face_id_transfer_sub: 'Sign-in and transfer confirmation',
    in_stock: 'In stock',
    next_delivery: 'Next → Delivery',
    cart_items_count: 'items',
    total_label: 'Total',
    recipient_label: 'Recipient',
    delivery_phone: 'Phone',
    delivery_address: 'Delivery address',
    pay_total: 'To pay',
    place_order: 'Place order',
    checkout_processing: 'Placing order…',
    catalog_tab: 'Catalog',
    product_search: 'Search products…',
    catalog_first_order_hint: 'Place your first order in the catalog.',
    receipt_short: 'Receipt',
    last_items: 'Last',
    card_physical: 'Physical',
    card_virtual: 'Virtual',
    card_valid_until: 'until',
    card_design_label: 'Design',
    change_label: 'Change',
    account_activity_month: 'Monthly account activity',
    operations_short: 'ops',
    spent_label: 'spent',
    account_balance_label: 'Account balance',
    design_action: 'Design',
    freeze_card: 'Freeze',
    unfreeze_card: 'Unfreeze',
    close_card: 'Close',
    error_boundary_title: 'Something went wrong',
    error_boundary_refresh: 'Reload page',
    analytics_prev_month_suffix: 'vs previous month',
    api_health_temporarily_unavailable: 'API is temporarily unavailable. Please try again in a few seconds.',
    api_health_status_unavailable: 'API status is unavailable.',
    api_health_no_connection: 'No connection to API. Check your network or try again later.',
    design_subtitle_gold: 'TaxTech',
    design_subtitle_forest: 'Deep green tone',
    design_subtitle_slate: 'Light metallic',
    design_subtitle_dark: 'Dark minimal look',
    design_subtitle_florence: 'Dome and old city',
    design_subtitle_venice: 'Canals and square',
    design_subtitle_tuscany_hills: 'Tuscan fields',
    design_subtitle_tuscany_villa: 'Warm landscape',
    today_label: 'Today',
    yesterday_label: 'Yesterday',
    no_new_notifications: 'No new notifications',
    demo_pin_unavailable: 'Demo mode: PIN change unavailable',
    demo_api_unavailable: 'Demo mode: API is not connected',
    no_card_for_design_change: 'No card available for design change',
    card_design_update_failed: 'Failed to update design',
    card_design_updated: 'Card design updated',
    card_issue_failed: 'Failed to issue card',
    new_card_issued: 'New card issued',
    card_short_label: 'Card',
    confirm_pin: 'Confirm PIN',
    pin_mismatch: 'PIN codes do not match',
    choose_style_then_issue: 'Choose a style, then issue a virtual card',
    selected_label: 'Selected',
    cancel_label: 'Cancel',
    period_week_short: 'W',
    period_month_short: 'M',
    period_year_short: 'Y',
    statement_pdf: 'PDF statement',
    copy_success: 'Copied',
    copy_failed: 'Failed to copy',
    last_items_badge: 'LAST',
    shipping_name_placeholder: 'Full name',
    shipping_address_placeholder: 'Kyiv, Khreshchatyk St 1, apt. 5',
    order_items_suffix: 'items',
    due_prefix: 'due',
    passwords_do_not_match: 'Passwords do not match',
    forgot_password_contact_support: 'Contact support to recover your password',
    full_name_placeholder: 'John Doe',
    data_load_failed: 'Failed to load data.',
    active_cards_metric: 'Active cards',
    cardholder_label: 'Cardholder',
    valid_label: 'Valid',
    transfer_placeholder_card: '4721 •••• •••• ••••',
    transfer_placeholder_account: 'AB-100011',
    filter_all: 'All',
    filter_income: 'Income',
    filter_outcome: 'Expenses',
    notifications_center: 'Notifications',
    balance_history_title: 'Balance History',
    achievements_title: 'Achievements',
    achievements_progress: 'completed',
    insights_title: 'Insights',
    tx_note_label: 'Note',
    tx_note_placeholder: 'Add a note...',
    tx_note_saved: 'Note saved',
    top_recipients_title: 'Frequent Recipients',
    mark_all_read: 'Mark all read',
    sent_label: 'transfers',
    sort_newest: 'Newest',
    sort_oldest: 'Oldest',
    sort_amount: 'Amount',
    dk_search: 'Search and commands',
    dk_search_ph: 'Find a page, action or transaction…',
    dk_group_go: 'Go to',
    dk_group_actions: 'Actions',
    dk_group_tx: 'Transactions',
    dk_no_results: 'Nothing found',
    dk_collapse: 'Collapse menu',
    dk_expand: 'Expand menu',
    dk_copy_account: 'Copy account number',
    dk_copied: 'Account number copied',
    dk_days_short: 'd',
    dk_this_month: 'this month',
    dk_hide_balance: 'Hide balance',
    dk_show_balance: 'Show balance',
    dk_total: 'Total',
    dk_to_navigate: 'navigate',
    dk_to_open: 'open',
    dk_to_close: 'close',
    dk_menu: 'Menu',
    dk_history_chart: 'Balance trend',
    dk_open: 'Open',
    dk_cat_payment: 'Payments',
    dk_cat_savings: 'Savings',
    dk_cat_marketplace: 'Shop',
    dk_cat_marketplace_invoice: 'Shop invoices',
    dk_cat_donation: 'Donations',
    dk_cat_credit: 'Credits',
    dk_cat_topup: 'Top-ups',
    dk_cat_other: 'Other',
    dk_login_title: 'A learning bank for virtual finance',
    dk_login_p1: 'Cards, transfers and deposits — in TAX tokens',
    dk_login_p2: 'Anti-fraud and 3-D Secure, like a real bank',
    dk_login_p3: 'No real money: everything is for study and research',
  },
  it: {
    user_fallback: 'Utente',
    greeting_morning: 'Buongiorno',
    greeting_day: 'Buon pomeriggio',
    greeting_evening: 'Buonasera',
    greeting_night: 'Buonanotte',
    tabs_overview: 'Panoramica',
    tabs_operations: 'Operazioni',
    tabs_cards: 'Carte',
    tabs_market: 'Negozio',
    tabs_profile: 'Profilo',
    quick_topup: 'Ricarica',
    quick_by_card: 'Alla carta',
    quick_by_account: 'Per conto',
    quick_market: 'Negozio',
    balance_total: 'Saldo totale',
    cards_mine: 'Le mie carte',
    all: 'Tutte',
    quick_actions: 'Azioni rapide',
    recent_activity: 'Attività recente',
    history: 'Cronologia',
    no_transactions_yet: 'Nessuna transazione',
    topup_or_transfer: 'Ricarica il conto o effettua un trasferimento',
    profile_verified: 'Verificato',
    profile_name: 'Nome',
    profile_phone: 'Telefono',
    profile_email: 'Email',
    profile_account: 'Conto',
    profile_security: 'Sicurezza',
    profile_password: 'Password',
    profile_change_photo: 'Cambia foto',
    profile_add_photo: 'Aggiungi foto',
    profile_remove_photo: 'Rimuovi',
    profile_change_password: 'Cambia password',
    profile_current_password: 'Password attuale',
    profile_new_password: 'Nuova password',
    profile_save: 'Salva',
    profile_logout: 'Esci',
    settings_language: 'Lingua',
    settings_language_sub: 'Interfaccia dell\'app',
    settings_notifications: 'Notifiche',
    settings_notif_tx: 'Transazioni',
    settings_notif_security: 'Sicurezza',
    settings_notif_promo: 'Offerte',
    settings_limits: 'Limiti di spesa',
    settings_limits_sub: 'Limite mensile per categoria',
    settings_limit_add: 'Aggiungi',
    settings_limit_spent: 'speso',
    settings_limit_of: 'di',
    settings_pin: 'Codice PIN',
    settings_pin_sub: 'Per confermare le operazioni',
    settings_pin_set: 'Imposta PIN',
    settings_pin_change: 'Cambia PIN',
    settings_pin_clear: 'Rimuovi PIN',
    settings_pin_active: 'PIN attivo',
    settings_app_info: 'Info',
    settings_version: 'Versione',
    settings_api_status: 'Stato API',
    settings_support: 'Supporto',
    dep_title: 'Depositi',
    dep_open: 'Apri deposito',
    dep_amount: 'Importo',
    dep_term: 'Durata',
    dep_rate: 'Tasso',
    dep_monthly: 'mesi',
    dep_interest: 'Interessi',
    dep_maturity: 'Scadenza',
    dep_days_left: 'giorni rimasti',
    dep_auto_renew: 'Rinnovo automatico',
    dep_close: 'Chiudi deposito',
    dep_close_early: 'Chiusura anticipata (senza interessi)',
    dep_status_active: 'Attivo',
    dep_status_matured: 'Scaduto',
    dep_status_closed: 'Chiuso',
    dep_status_early: 'Chiuso anticipatamente',
    dep_no_items: 'Nessun deposito attivo',
    dep_min_amount: 'Minimo — 500 TAX',
    dep_accrued: 'Maturato',
    dep_total_payout: 'Totale rimborso',
    lang_uk: 'Ucraino',
    lang_en: 'Inglese',
    lang_it: 'Italiano',
    lang_de: 'Tedesco',
    lang_ru: 'Russo',
    personal_cabinet: 'Private banking',
    face_id_unavailable: 'Non disponibile su questo dispositivo',
    push_notifications: 'Notifiche push',
    unavailable: 'Non disponibile',
    no_change: 'Nessuna variazione',
    new_cash_flow: 'Nuovo flusso di cassa',
    no_dynamics: 'Nessuna dinamica',
    receipt_opened: 'Ricevuta aperta',
    request_error: 'Errore di richiesta.',
    transfer_topup_title: 'Ricarica conto',
    transfer_by_card_title: 'Trasferimento alla carta',
    transfer_by_account_title: 'Trasferimento per conto',
    transfer_card_number: 'Numero carta',
    transfer_account_number: 'Numero conto',
    transfer_optional_desc: 'Descrizione (opzionale)',
    transfer_comment: 'Commento',
    amount_label: 'Importo (TAX)',
    enter_amount: 'Inserisci importo',
    enter_recipient: 'Inserisci destinatario',
    session_expired: 'Sessione scaduta. Accedi di nuovo.',
    operation_error: 'Errore operazione',
    topup_success: 'Conto ricaricato di',
    transfer_success: 'Trasferimento eseguito per',
    cards_not_issued: 'Nessuna carta emessa',
    cards_issue_hint: 'Vai alla sezione Carte per emettere la tua prima carta.',
    open_cards: 'Apri carte',
    spending_this_month: 'Spese di questo mese',
    insufficient_spend_data: 'Dati insufficienti per suddividere le spese.',
    spend_transfer: 'Trasferimenti',
    spend_food: 'Cibo',
    spend_transport: 'Trasporto',
    spend_utility: 'Utenze',
    spend_shopping: 'Shopping',
    spend_subscription: 'Abbonamenti',
    cards_title: 'Le mie carte',
    card_not_found: 'Carta non trovata.',
    pin_change_error: 'Errore cambio PIN',
    pin_saved: 'PIN carta aggiornato',
    card_blocked: 'Carta bloccata',
    card_unblocked: 'Carta sbloccata',
    card_closed: 'Carta chiusa',
    card_active_status: 'Attiva',
    card_frozen_status: 'Bloccata',
    card_design_error: 'Errore design carta',
    card_details: 'Dettagli',
    account_label: 'Conto',
    new_pin_4_digits: 'Nuovo PIN (4 cifre)',
    saving: 'Salvataggio…',
    save_pin: 'Salva PIN',
    operations_title: 'Operazioni',
    download_csv: 'Scarica CSV',
    search_transactions: 'Cerca transazioni...',
    nothing_found_for: 'Nessun risultato per',
    download_receipt: 'Scarica ricevuta',
    receipt_download_error: 'Errore scaricamento ricevuta',
    download_error: 'Errore di download',
    export_error: 'Errore esportazione',
    statement_error: 'Errore estratto conto',
    face_id_on: 'Face ID attivato',
    face_id_off: 'Face ID disattivato',
    password_changed: 'Password cambiata con successo',
    pick_image: 'Scegli un\'immagine',
    photo_too_large: 'Foto troppo grande (max 3MB)',
    photo_read_error: 'Impossibile leggere la foto',
    photo_updated: 'Foto profilo aggiornata',
    photo_upload_error: 'Impossibile caricare la foto',
    photo_removed: 'Foto rimossa',
    profile_photo_alt: 'Foto profilo',
    market_out_of_stock: 'Non disponibile',
    add_to_cart: 'Aggiungi al carrello',
    cart_title: 'Carrello',
    delivery_title: 'Consegna',
    cart_empty: 'Carrello vuoto',
    added_to_cart: 'aggiunto al carrello',
    checkout_success: 'Ordine effettuato!',
    checkout_error: 'Errore checkout',
    orders_tab: 'Ordini',
    invoices_tab: 'Fatture',
    market_title: 'Negozio',
    loading: 'Caricamento…',
    market_empty: 'Negozio vuoto',
    try_another_query: 'Prova un\'altra ricerca',
    no_results: 'Nessun risultato',
    products_not_added: 'I prodotti non sono ancora stati aggiunti.',
    orders_empty: 'Nessun ordine',
    invoices_empty: 'Nessuna fattura',
    invoices_after_orders: 'Le fatture appariranno dopo gli ordini.',
    invoice_label: 'Fattura',
    order_label: 'Ordine',
    login_tab: 'Accesso',
    register_tab: 'Registrazione',
    wait_processing: 'Elaborazione…',
    login_with_face_id: 'Accedi con Face ID',
    full_name_label: 'Nome completo',
    email_label: 'Email',
    phone_or_email: 'Telefono o Email',
    phone_or_email_placeholder: 'Telefono o email',
    password_label: 'Password',
    forgot_password: 'Password dimenticata?',
    confirm_password: 'Conferma password',
    repeat_password: 'Ripeti password',
    sign_in: 'Accedi',
    create_account: 'Crea account',
    issue_card: 'Emetti carta',
    creating: 'Creazione...',
    invalid_credentials: 'Dati non validi',
    registration_error: 'Errore registrazione',
    verification_error: 'Errore verifica',
    face_id_error: 'Errore Face ID',
    loading_data: 'Caricamento dati...',
    change_pin: 'Cambia PIN',
    choose_card_design: 'Scegli il design della carta',
    issue_new_card: 'Emissione nuova carta',
    applying: 'Applicazione…',
    apply_design: 'Applica design',
    issue_card_full: 'Emetti carta',
    face_id_transfer_sub: 'Accesso e conferma trasferimenti',
    in_stock: 'Disponibili',
    next_delivery: 'Avanti → Consegna',
    cart_items_count: 'articoli',
    total_label: 'Totale',
    recipient_label: 'Destinatario',
    delivery_phone: 'Telefono',
    delivery_address: 'Indirizzo di consegna',
    pay_total: 'Da pagare',
    place_order: 'Conferma ordine',
    checkout_processing: 'Ordine in corso…',
    catalog_tab: 'Catalogo',
    product_search: 'Cerca prodotti…',
    catalog_first_order_hint: 'Effettua il primo ordine dal catalogo.',
    receipt_short: 'Ricevuta',
    last_items: 'Ultimi',
    card_physical: 'Fisica',
    card_virtual: 'Virtuale',
    card_valid_until: 'fino al',
    card_design_label: 'Design',
    change_label: 'Cambia',
    account_activity_month: 'Attività mensile del conto',
    operations_short: 'op.',
    spent_label: 'spesi',
    account_balance_label: 'Saldo conto',
    design_action: 'Design',
    freeze_card: 'Blocca',
    unfreeze_card: 'Sblocca',
    close_card: 'Chiudi',
    error_boundary_title: 'Qualcosa è andato storto',
    error_boundary_refresh: 'Ricarica pagina',
    analytics_prev_month_suffix: 'rispetto al mese scorso',
    api_health_temporarily_unavailable: 'API temporaneamente non disponibile. Riprova tra qualche secondo.',
    api_health_status_unavailable: 'Stato API non disponibile.',
    api_health_no_connection: 'Nessuna connessione all\'API. Controlla la rete o riprova più tardi.',
    design_subtitle_gold: 'TaxTech',
    design_subtitle_forest: 'Verde profondo',
    design_subtitle_slate: 'Metallico chiaro',
    design_subtitle_dark: 'Minimal scuro',
    design_subtitle_florence: 'Cupola e città antica',
    design_subtitle_venice: 'Canali e piazza',
    design_subtitle_tuscany_hills: 'Campi toscani',
    design_subtitle_tuscany_villa: 'Paesaggio caldo',
    today_label: 'Oggi',
    yesterday_label: 'Ieri',
    no_new_notifications: 'Nessuna nuova notifica',
    demo_pin_unavailable: 'Modalità demo: cambio PIN non disponibile',
    demo_api_unavailable: 'Modalità demo: API non connessa',
    no_card_for_design_change: 'Nessuna carta per cambiare design',
    card_design_update_failed: 'Impossibile aggiornare il design',
    card_design_updated: 'Design della carta aggiornato',
    card_issue_failed: 'Impossibile emettere la carta',
    new_card_issued: 'Nuova carta emessa',
    card_short_label: 'Carta',
    confirm_pin: 'Conferma PIN',
    pin_mismatch: 'I PIN non coincidono',
    choose_style_then_issue: 'Scegli uno stile, poi emetti una carta virtuale',
    selected_label: 'Selezionato',
    cancel_label: 'Annulla',
    period_week_short: 'S',
    period_month_short: 'M',
    period_year_short: 'A',
    statement_pdf: 'Estratto PDF',
    copy_success: 'Copiato',
    copy_failed: 'Impossibile copiare',
    last_items_badge: 'ULTIMI',
    shipping_name_placeholder: 'Nome e cognome',
    shipping_address_placeholder: 'Kyiv, via Khreshchatyk 1, apt. 5',
    order_items_suffix: 'art.',
    due_prefix: 'entro',
    passwords_do_not_match: 'Le password non coincidono',
    forgot_password_contact_support: 'Contatta il supporto per recuperare la password',
    full_name_placeholder: 'Mario Rossi',
    data_load_failed: 'Impossibile caricare i dati.',
    active_cards_metric: 'Carte attive',
    cardholder_label: 'Cardholder',
    valid_label: 'Valid',
    transfer_placeholder_card: '4721 •••• •••• ••••',
    transfer_placeholder_account: 'AB-100011',
    filter_all: 'Tutti',
    filter_income: 'Entrate',
    filter_outcome: 'Uscite',
    notifications_center: 'Notifiche',
    balance_history_title: 'Storico Saldo',
    achievements_title: 'Traguardi',
    achievements_progress: 'completati',
    insights_title: 'Analisi',
    tx_note_label: 'Nota',
    tx_note_placeholder: 'Aggiungi una nota...',
    tx_note_saved: 'Nota salvata',
    top_recipients_title: 'Destinatari frequenti',
    mark_all_read: 'Segna tutto come letto',
    sent_label: 'trasferimenti',
    sort_newest: 'Nuovi',
    sort_oldest: 'Vecchi',
    sort_amount: 'Importo',
    dk_search: 'Cerca e comandi',
    dk_search_ph: 'Trova una pagina, un’azione o un’operazione…',
    dk_group_go: 'Vai a',
    dk_group_actions: 'Azioni',
    dk_group_tx: 'Operazioni',
    dk_no_results: 'Nessun risultato',
    dk_collapse: 'Comprimi il menu',
    dk_expand: 'Espandi il menu',
    dk_copy_account: 'Copia il numero del conto',
    dk_copied: 'Numero del conto copiato',
    dk_days_short: 'g',
    dk_this_month: 'questo mese',
    dk_hide_balance: 'Nascondi il saldo',
    dk_show_balance: 'Mostra il saldo',
    dk_total: 'Totale',
    dk_to_navigate: 'navigare',
    dk_to_open: 'aprire',
    dk_to_close: 'chiudere',
    dk_menu: 'Menu',
    dk_history_chart: 'Andamento del saldo',
    dk_open: 'Apri',
    dk_cat_payment: 'Pagamenti',
    dk_cat_savings: 'Risparmi',
    dk_cat_marketplace: 'Negozio',
    dk_cat_marketplace_invoice: 'Fatture del negozio',
    dk_cat_donation: 'Donazioni',
    dk_cat_credit: 'Crediti',
    dk_cat_topup: 'Ricariche',
    dk_cat_other: 'Altro',
    dk_login_title: 'Una banca didattica per la finanza virtuale',
    dk_login_p1: 'Carte, bonifici e depositi — in token TAX',
    dk_login_p2: 'Antifrode e 3-D Secure, come in una banca vera',
    dk_login_p3: 'Nessun denaro reale: tutto per studio e ricerca',
  },
  de: {
    user_fallback: 'Nutzer',
    greeting_morning: 'Guten Morgen',
    greeting_day: 'Guten Tag',
    greeting_evening: 'Guten Abend',
    greeting_night: 'Gute Nacht',
    tabs_overview: 'Übersicht',
    tabs_operations: 'Umsätze',
    tabs_cards: 'Karten',
    tabs_market: 'Shop',
    tabs_profile: 'Profil',
    quick_topup: 'Aufladen',
    quick_by_card: 'An Karte',
    quick_by_account: 'An Konto',
    quick_market: 'Shop',
    balance_total: 'Gesamtsaldo',
    cards_mine: 'Meine Karten',
    all: 'Alle',
    quick_actions: 'Schnellaktionen',
    recent_activity: 'Letzte Aktivität',
    history: 'Verlauf',
    no_transactions_yet: 'Noch keine Umsätze',
    topup_or_transfer: 'Laden Sie Ihr Konto auf oder überweisen Sie',
    profile_verified: 'Verifiziert',
    profile_name: 'Name',
    profile_phone: 'Telefon',
    profile_email: 'E-Mail',
    profile_account: 'Konto',
    profile_security: 'Sicherheit',
    profile_password: 'Passwort',
    profile_change_photo: 'Foto ändern',
    profile_add_photo: 'Foto hinzufügen',
    profile_remove_photo: 'Entfernen',
    profile_change_password: 'Passwort ändern',
    profile_current_password: 'Aktuelles Passwort',
    profile_new_password: 'Neues Passwort',
    profile_save: 'Speichern',
    profile_logout: 'Abmelden',
    settings_language: 'Sprache',
    settings_language_sub: 'App-Oberfläche',
    settings_notifications: 'Mitteilungen',
    settings_notif_tx: 'Umsätze',
    settings_notif_security: 'Sicherheit',
    settings_notif_promo: 'Aktionen und Angebote',
    settings_limits: 'Budgetlimits',
    settings_limits_sub: 'Monatliches Ausgabenlimit pro Kategorie',
    settings_limit_add: 'Limit hinzufügen',
    settings_limit_spent: 'ausgegeben',
    settings_limit_of: 'von',
    settings_pin: 'PIN-Code',
    settings_pin_sub: 'Zum Bestätigen von Vorgängen',
    settings_pin_set: 'PIN festlegen',
    settings_pin_change: 'PIN ändern',
    settings_pin_clear: 'PIN entfernen',
    settings_pin_active: 'PIN ist festgelegt',
    settings_app_info: 'Über die App',
    settings_version: 'Version',
    settings_api_status: 'API-Status',
    settings_support: 'Support',
    dep_title: 'Einlagen',
    dep_open: 'Einlage eröffnen',
    dep_amount: 'Einlagebetrag',
    dep_term: 'Laufzeit',
    dep_rate: 'Zinssatz',
    dep_monthly: 'Mon.',
    dep_interest: 'Zinsen',
    dep_maturity: 'Fälligkeit',
    dep_days_left: 'Tage übrig',
    dep_auto_renew: 'Automatisch verlängern',
    dep_close: 'Einlage schließen',
    dep_close_early: 'Vorzeitig schließen (ohne Zinsen)',
    dep_status_active: 'Aktiv',
    dep_status_matured: 'Fällig',
    dep_status_closed: 'Geschlossen',
    dep_status_early: 'Vorzeitig geschlossen',
    dep_no_items: 'Keine aktiven Einlagen',
    dep_min_amount: 'Mindestbetrag 500 TAX',
    dep_accrued: 'Aufgelaufen',
    dep_total_payout: 'Auszahlung',
    lang_uk: 'Ukrainisch',
    lang_en: 'Englisch',
    lang_it: 'Italienisch',
    lang_de: 'Deutsch',
    lang_ru: 'Russisch',
    personal_cabinet: 'Persönliches Banking',
    face_id_unavailable: 'Auf diesem Gerät nicht verfügbar',
    push_notifications: 'Push-Mitteilungen',
    unavailable: 'Nicht verfügbar',
    no_change: 'Keine Änderung',
    new_cash_flow: 'Neue Bewegung',
    no_dynamics: 'Keine Entwicklung',
    receipt_opened: 'Beleg geöffnet',
    request_error: 'Anfragefehler.',
    transfer_topup_title: 'Konto aufladen',
    transfer_by_card_title: 'Überweisung an Karte',
    transfer_by_account_title: 'Überweisung an Konto',
    transfer_card_number: 'Kartennummer',
    transfer_account_number: 'Kontonummer',
    transfer_optional_desc: 'Beschreibung (optional)',
    transfer_comment: 'Kommentar',
    amount_label: 'Betrag (TAX)',
    enter_amount: 'Betrag eingeben',
    enter_recipient: 'Empfänger eingeben',
    session_expired: 'Sitzung abgelaufen. Bitte erneut anmelden.',
    operation_error: 'Fehler beim Vorgang',
    topup_success: 'Konto aufgeladen um',
    transfer_success: 'Überweisung ausgeführt über',
    cards_not_issued: 'Noch keine Karten ausgegeben',
    cards_issue_hint: 'Gehen Sie zu Karten, um Ihre erste Karte auszugeben.',
    open_cards: 'Karten öffnen',
    spending_this_month: 'Ausgaben in diesem Monat',
    insufficient_spend_data: 'Zu wenig Daten für eine Aufschlüsselung.',
    spend_transfer: 'Überweisungen',
    spend_food: 'Essen',
    spend_transport: 'Verkehr',
    spend_utility: 'Nebenkosten',
    spend_shopping: 'Einkäufe',
    spend_subscription: 'Abos',
    cards_title: 'Meine Karten',
    card_not_found: 'Karte nicht gefunden.',
    pin_change_error: 'Fehler beim Ändern der PIN',
    pin_saved: 'Karten-PIN geändert',
    card_blocked: 'Karte gesperrt',
    card_unblocked: 'Karte entsperrt',
    card_closed: 'Karte geschlossen',
    card_active_status: 'Aktiv',
    card_frozen_status: 'Gesperrt',
    card_design_error: 'Fehler beim Kartendesign',
    card_details: 'Details',
    account_label: 'Konto',
    new_pin_4_digits: 'Neue PIN (4 Ziffern)',
    saving: 'Wird gespeichert…',
    save_pin: 'PIN speichern',
    operations_title: 'Umsätze',
    download_csv: 'CSV herunterladen',
    search_transactions: 'Umsätze suchen...',
    nothing_found_for: 'Nichts gefunden für',
    download_receipt: 'Beleg herunterladen',
    receipt_download_error: 'Fehler beim Herunterladen des Belegs',
    download_error: 'Fehler beim Herunterladen',
    export_error: 'Exportfehler',
    statement_error: 'Fehler beim Kontoauszug',
    face_id_on: 'Face ID aktiviert',
    face_id_off: 'Face ID deaktiviert',
    password_changed: 'Passwort erfolgreich geändert',
    pick_image: 'Bild auswählen',
    photo_too_large: 'Foto zu groß (max. 3 MB)',
    photo_read_error: 'Foto konnte nicht gelesen werden',
    photo_updated: 'Profilfoto aktualisiert',
    photo_upload_error: 'Foto konnte nicht hochgeladen werden',
    photo_removed: 'Foto entfernt',
    profile_photo_alt: 'Profilfoto',
    market_out_of_stock: 'Nicht vorrätig',
    add_to_cart: 'In den Warenkorb',
    cart_title: 'Warenkorb',
    delivery_title: 'Lieferung',
    cart_empty: 'Warenkorb ist leer',
    added_to_cart: 'zum Warenkorb hinzugefügt',
    checkout_success: 'Bestellung aufgegeben!',
    checkout_error: 'Fehler bei der Bestellung',
    orders_tab: 'Bestellungen',
    invoices_tab: 'Rechnungen',
    market_title: 'Shop',
    loading: 'Wird geladen…',
    market_empty: 'Der Shop ist leer',
    try_another_query: 'Versuchen Sie eine andere Suche',
    no_results: 'Nichts gefunden',
    products_not_added: 'Noch keine Produkte.',
    orders_empty: 'Noch keine Bestellungen',
    invoices_empty: 'Noch keine Rechnungen',
    invoices_after_orders: 'Rechnungen erscheinen nach Ihren Bestellungen.',
    invoice_label: 'Rechnung',
    order_label: 'Bestellung',
    login_tab: 'Anmelden',
    register_tab: 'Registrieren',
    wait_processing: 'Wird verarbeitet…',
    login_with_face_id: 'Mit Face ID anmelden',
    full_name_label: 'Vollständiger Name',
    email_label: 'E-Mail',
    phone_or_email: 'Telefon oder E-Mail',
    phone_or_email_placeholder: 'Telefon oder E-Mail',
    password_label: 'Passwort',
    forgot_password: 'Passwort vergessen?',
    confirm_password: 'Passwort bestätigen',
    repeat_password: 'Passwort wiederholen',
    sign_in: 'Anmelden',
    create_account: 'Konto erstellen',
    issue_card: 'Karte ausgeben',
    creating: 'Wird erstellt...',
    invalid_credentials: 'Ungültige Zugangsdaten',
    registration_error: 'Fehler bei der Registrierung',
    verification_error: 'Fehler bei der Verifizierung',
    face_id_error: 'Face-ID-Fehler',
    loading_data: 'Daten werden geladen...',
    change_pin: 'PIN ändern',
    choose_card_design: 'Kartendesign wählen',
    issue_new_card: 'Neue Karte ausgeben',
    applying: 'Wird angewendet…',
    apply_design: 'Design übernehmen',
    issue_card_full: 'Karte ausgeben',
    face_id_transfer_sub: 'Anmeldung und Bestätigung von Überweisungen',
    in_stock: 'Vorrätig',
    next_delivery: 'Weiter → Lieferung',
    cart_items_count: 'Artikel',
    total_label: 'Gesamt',
    recipient_label: 'Empfänger',
    delivery_phone: 'Telefon',
    delivery_address: 'Lieferadresse',
    pay_total: 'Zu zahlen',
    place_order: 'Bestellung aufgeben',
    checkout_processing: 'Bestellung läuft…',
    catalog_tab: 'Katalog',
    product_search: 'Produkte suchen…',
    catalog_first_order_hint: 'Geben Sie Ihre erste Bestellung im Katalog auf.',
    receipt_short: 'Beleg',
    last_items: 'Letzte',
    card_physical: 'Physisch',
    card_virtual: 'Virtuell',
    card_valid_until: 'bis',
    card_design_label: 'Design',
    change_label: 'Ändern',
    account_activity_month: 'Kontoaktivität im Monat',
    operations_short: 'Vorg.',
    spent_label: 'ausgegeben',
    account_balance_label: 'Kontostand',
    design_action: 'Design',
    freeze_card: 'Sperren',
    unfreeze_card: 'Entsperren',
    close_card: 'Schließen',
    error_boundary_title: 'Etwas ist schiefgelaufen',
    error_boundary_refresh: 'Seite neu laden',
    analytics_prev_month_suffix: 'ggü. Vormonat',
    api_health_temporarily_unavailable: 'Die API ist vorübergehend nicht erreichbar. Bitte in ein paar Sekunden erneut versuchen.',
    api_health_status_unavailable: 'API-Status nicht verfügbar.',
    api_health_no_connection: 'Keine Verbindung zur API. Prüfen Sie das Netz oder versuchen Sie es später.',
    design_subtitle_gold: 'TaxTech',
    design_subtitle_forest: 'Tiefes Grün',
    design_subtitle_slate: 'Helles Metallic',
    design_subtitle_dark: 'Dunkel und minimal',
    design_subtitle_florence: 'Kuppel und Altstadt',
    design_subtitle_venice: 'Kanäle und Platz',
    design_subtitle_tuscany_hills: 'Toskanische Felder',
    design_subtitle_tuscany_villa: 'Warme Landschaft',
    today_label: 'Heute',
    yesterday_label: 'Gestern',
    no_new_notifications: 'Keine neuen Mitteilungen',
    demo_pin_unavailable: 'Demomodus: PIN-Änderung nicht verfügbar',
    demo_api_unavailable: 'Demomodus: API nicht verbunden',
    no_card_for_design_change: 'Keine Karte für einen Designwechsel',
    card_design_update_failed: 'Design konnte nicht geändert werden',
    card_design_updated: 'Kartendesign geändert',
    card_issue_failed: 'Karte konnte nicht ausgegeben werden',
    new_card_issued: 'Neue Karte ausgegeben',
    card_short_label: 'Karte',
    confirm_pin: 'PIN bestätigen',
    pin_mismatch: 'Die PINs stimmen nicht überein',
    choose_style_then_issue: 'Stil wählen, dann eine virtuelle Karte ausgeben',
    selected_label: 'Ausgewählt',
    cancel_label: 'Abbrechen',
    period_week_short: 'W',
    period_month_short: 'M',
    period_year_short: 'J',
    statement_pdf: 'Kontoauszug PDF',
    copy_success: 'Kopiert',
    copy_failed: 'Kopieren fehlgeschlagen',
    last_items_badge: 'LETZTE',
    shipping_name_placeholder: 'Vor- und Nachname',
    shipping_address_placeholder: 'Kyjiw, Chreschtschatyk 1, Whg. 5',
    order_items_suffix: 'Pos.',
    due_prefix: 'bis',
    passwords_do_not_match: 'Die Passwörter stimmen nicht überein',
    forgot_password_contact_support: 'Wenden Sie sich an den Support, um Ihr Passwort wiederherzustellen',
    full_name_placeholder: 'Max Mustermann',
    data_load_failed: 'Daten konnten nicht geladen werden.',
    active_cards_metric: 'Aktive Karten',
    cardholder_label: 'Cardholder',
    valid_label: 'Valid',
    transfer_placeholder_card: '4721 •••• •••• ••••',
    transfer_placeholder_account: 'AB-100011',
    filter_all: 'Alle',
    filter_income: 'Eingänge',
    filter_outcome: 'Ausgaben',
    notifications_center: 'Mitteilungen',
    balance_history_title: 'Saldoverlauf',
    achievements_title: 'Erfolge',
    achievements_progress: 'erledigt',
    insights_title: 'Analysen',
    tx_note_label: 'Notiz',
    tx_note_placeholder: 'Notiz hinzufügen...',
    tx_note_saved: 'Notiz gespeichert',
    top_recipients_title: 'Häufige Empfänger',
    mark_all_read: 'Alle als gelesen markieren',
    sent_label: 'Überweisungen',
    sort_newest: 'Neueste',
    sort_oldest: 'Älteste',
    sort_amount: 'Betrag',
    dk_search: 'Suche und Befehle',
    dk_search_ph: 'Seite, Aktion oder Umsatz finden…',
    dk_group_go: 'Gehe zu',
    dk_group_actions: 'Aktionen',
    dk_group_tx: 'Umsätze',
    dk_no_results: 'Nichts gefunden',
    dk_collapse: 'Menü einklappen',
    dk_expand: 'Menü ausklappen',
    dk_copy_account: 'Kontonummer kopieren',
    dk_copied: 'Kontonummer kopiert',
    dk_days_short: 'T',
    dk_this_month: 'diesen Monat',
    dk_hide_balance: 'Saldo ausblenden',
    dk_show_balance: 'Saldo anzeigen',
    dk_total: 'Gesamt',
    dk_to_navigate: 'navigieren',
    dk_to_open: 'öffnen',
    dk_to_close: 'schließen',
    dk_menu: 'Menü',
    dk_history_chart: 'Saldoentwicklung',
    dk_open: 'Öffnen',
    dk_cat_payment: 'Zahlungen',
    dk_cat_savings: 'Ersparnisse',
    dk_cat_marketplace: 'Shop',
    dk_cat_marketplace_invoice: 'Shop-Rechnungen',
    dk_cat_donation: 'Spenden',
    dk_cat_credit: 'Kredite',
    dk_cat_topup: 'Aufladungen',
    dk_cat_other: 'Sonstiges',
    dk_login_title: 'Eine Lernbank für virtuelle Finanzen',
    dk_login_p1: 'Karten, Überweisungen und Einlagen — in TAX-Token',
    dk_login_p2: 'Betrugsschutz und 3-D Secure wie bei einer echten Bank',
    dk_login_p3: 'Kein echtes Geld: alles für Lernen und Forschung',
  },
  ru: {
    user_fallback: 'Пользователь',
    greeting_morning: 'Доброе утро',
    greeting_day: 'Добрый день',
    greeting_evening: 'Добрый вечер',
    greeting_night: 'Доброй ночи',
    tabs_overview: 'Обзор',
    tabs_operations: 'Операции',
    tabs_cards: 'Карты',
    tabs_market: 'Магазин',
    tabs_profile: 'Профиль',
    quick_topup: 'Пополнить',
    quick_by_card: 'На карту',
    quick_by_account: 'По счёту',
    quick_market: 'Магазин',
    balance_total: 'Общий баланс',
    cards_mine: 'Мои карты',
    all: 'Все',
    quick_actions: 'Быстрые действия',
    recent_activity: 'Последняя активность',
    history: 'История',
    no_transactions_yet: 'Операций пока нет',
    topup_or_transfer: 'Пополните счёт или сделайте перевод',
    profile_verified: 'Верифицирован',
    profile_name: 'Имя',
    profile_phone: 'Телефон',
    profile_email: 'Email',
    profile_account: 'Счёт',
    profile_security: 'Безопасность',
    profile_password: 'Пароль',
    profile_change_photo: 'Сменить фото',
    profile_add_photo: 'Добавить фото',
    profile_remove_photo: 'Удалить',
    profile_change_password: 'Сменить пароль',
    profile_current_password: 'Текущий пароль',
    profile_new_password: 'Новый пароль',
    profile_save: 'Сохранить',
    profile_logout: 'Выйти из аккаунта',
    settings_language: 'Язык',
    settings_language_sub: 'Интерфейс приложения',
    settings_notifications: 'Уведомления',
    settings_notif_tx: 'Операции',
    settings_notif_security: 'Безопасность',
    settings_notif_promo: 'Акции и предложения',
    settings_limits: 'Бюджетные лимиты',
    settings_limits_sub: 'Месячный лимит расходов по категории',
    settings_limit_add: 'Добавить лимит',
    settings_limit_spent: 'потрачено',
    settings_limit_of: 'из',
    settings_pin: 'PIN-код',
    settings_pin_sub: 'Для подтверждения операций',
    settings_pin_set: 'Установить PIN',
    settings_pin_change: 'Сменить PIN',
    settings_pin_clear: 'Удалить PIN',
    settings_pin_active: 'PIN установлен',
    settings_app_info: 'О приложении',
    settings_version: 'Версия',
    settings_api_status: 'Статус API',
    settings_support: 'Поддержка',
    dep_title: 'Депозиты',
    dep_open: 'Открыть депозит',
    dep_amount: 'Сумма депозита',
    dep_term: 'Срок',
    dep_rate: 'Ставка',
    dep_monthly: 'мес.',
    dep_interest: 'Начисления',
    dep_maturity: 'Дата окончания',
    dep_days_left: 'дней осталось',
    dep_auto_renew: 'Автопролонгация',
    dep_close: 'Закрыть депозит',
    dep_close_early: 'Досрочное закрытие (без процентов)',
    dep_status_active: 'Активный',
    dep_status_matured: 'Завершён',
    dep_status_closed: 'Закрыт',
    dep_status_early: 'Закрыт досрочно',
    dep_no_items: 'У вас нет активных депозитов',
    dep_min_amount: 'Минимальная сумма — 500 TAX',
    dep_accrued: 'Начислено',
    dep_total_payout: 'К выплате',
    lang_uk: 'Украинский',
    lang_en: 'Английский',
    lang_it: 'Итальянский',
    lang_de: 'Немецкий',
    lang_ru: 'Русский',
    personal_cabinet: 'Личный кабинет',
    face_id_unavailable: 'Недоступно на этом устройстве',
    push_notifications: 'Push-уведомления',
    unavailable: 'Недоступно',
    no_change: 'Без изменений',
    new_cash_flow: 'Новое движение средств',
    no_dynamics: 'Без динамики',
    receipt_opened: 'Чек открыт',
    request_error: 'Ошибка запроса.',
    transfer_topup_title: 'Пополнить счёт',
    transfer_by_card_title: 'Перевод на карту',
    transfer_by_account_title: 'Перевод по счёту',
    transfer_card_number: 'Номер карты',
    transfer_account_number: 'Номер счёта',
    transfer_optional_desc: 'Описание (необязательно)',
    transfer_comment: 'Комментарий',
    amount_label: 'Сумма (TAX)',
    enter_amount: 'Укажите сумму',
    enter_recipient: 'Укажите получателя',
    session_expired: 'Сессия завершилась. Войдите снова.',
    operation_error: 'Ошибка операции',
    topup_success: 'Счёт пополнен на',
    transfer_success: 'Перевод выполнен на',
    cards_not_issued: 'Карты ещё не выпущены',
    cards_issue_hint: 'Перейдите в раздел «Карты», чтобы выпустить первую карту.',
    open_cards: 'Открыть карты',
    spending_this_month: 'Расходы в этом месяце',
    insufficient_spend_data: 'Недостаточно данных для разбивки расходов.',
    spend_transfer: 'Переводы',
    spend_food: 'Еда',
    spend_transport: 'Транспорт',
    spend_utility: 'Коммунальные',
    spend_shopping: 'Покупки',
    spend_subscription: 'Подписки',
    cards_title: 'Мои карты',
    card_not_found: 'Карта не найдена.',
    pin_change_error: 'Ошибка смены PIN',
    pin_saved: 'PIN карты изменён',
    card_blocked: 'Карта заморожена',
    card_unblocked: 'Карта разморожена',
    card_closed: 'Карта закрыта',
    card_active_status: 'Активна',
    card_frozen_status: 'Заморожена',
    card_design_error: 'Ошибка дизайна карты',
    card_details: 'Детали',
    account_label: 'Счёт',
    new_pin_4_digits: 'Новый PIN (4 цифры)',
    saving: 'Сохранение…',
    save_pin: 'Сохранить PIN',
    operations_title: 'Операции',
    download_csv: 'Скачать CSV',
    search_transactions: 'Поиск операций...',
    nothing_found_for: 'Ничего не найдено по запросу',
    download_receipt: 'Скачать чек',
    receipt_download_error: 'Ошибка загрузки чека',
    download_error: 'Ошибка загрузки',
    export_error: 'Ошибка экспорта',
    statement_error: 'Ошибка выписки',
    face_id_on: 'Face ID включён',
    face_id_off: 'Face ID выключен',
    password_changed: 'Пароль успешно изменён',
    pick_image: 'Выберите изображение',
    photo_too_large: 'Фото слишком большое (до 3 МБ)',
    photo_read_error: 'Не удалось прочитать фото',
    photo_updated: 'Фото профиля обновлено',
    photo_upload_error: 'Не удалось загрузить фото',
    photo_removed: 'Фото удалено',
    profile_photo_alt: 'Фото профиля',
    market_out_of_stock: 'Нет в наличии',
    add_to_cart: 'В корзину',
    cart_title: 'Корзина',
    delivery_title: 'Доставка',
    cart_empty: 'Корзина пуста',
    added_to_cart: 'добавлено в корзину',
    checkout_success: 'Заказ оформлен!',
    checkout_error: 'Ошибка оформления',
    orders_tab: 'Заказы',
    invoices_tab: 'Инвойсы',
    market_title: 'Магазин',
    loading: 'Загрузка…',
    market_empty: 'Магазин пуст',
    try_another_query: 'Попробуйте другой запрос',
    no_results: 'Ничего не найдено',
    products_not_added: 'Товары ещё не добавлены.',
    orders_empty: 'Заказов пока нет',
    invoices_empty: 'Инвойсов пока нет',
    invoices_after_orders: 'Инвойсы появятся после оформления заказов.',
    invoice_label: 'Инвойс',
    order_label: 'Заказ',
    login_tab: 'Вход',
    register_tab: 'Регистрация',
    wait_processing: 'Обработка…',
    login_with_face_id: 'Войти с Face ID',
    full_name_label: 'Полное имя',
    email_label: 'Email',
    phone_or_email: 'Телефон или Email',
    phone_or_email_placeholder: 'Телефон или email',
    password_label: 'Пароль',
    forgot_password: 'Забыли пароль?',
    confirm_password: 'Подтвердите пароль',
    repeat_password: 'Повторите пароль',
    sign_in: 'Войти',
    create_account: 'Создать аккаунт',
    issue_card: 'Выпустить',
    creating: 'Создание...',
    invalid_credentials: 'Неверные данные',
    registration_error: 'Ошибка регистрации',
    verification_error: 'Ошибка верификации',
    face_id_error: 'Ошибка Face ID',
    loading_data: 'Загрузка данных...',
    change_pin: 'Сменить PIN',
    choose_card_design: 'Выберите дизайн карты',
    issue_new_card: 'Выпуск новой карты',
    applying: 'Применение…',
    apply_design: 'Применить дизайн',
    issue_card_full: 'Выпустить карту',
    face_id_transfer_sub: 'Вход и подтверждение переводов',
    in_stock: 'В наличии',
    next_delivery: 'Далее → Доставка',
    cart_items_count: 'товаров',
    total_label: 'Итого',
    recipient_label: 'Получатель',
    delivery_phone: 'Телефон',
    delivery_address: 'Адрес доставки',
    pay_total: 'К оплате',
    place_order: 'Оформить заказ',
    checkout_processing: 'Оформление…',
    catalog_tab: 'Каталог',
    product_search: 'Поиск товаров…',
    catalog_first_order_hint: 'Оформите первый заказ в каталоге.',
    receipt_short: 'Чек',
    last_items: 'Последних',
    card_physical: 'Физическая',
    card_virtual: 'Виртуальная',
    card_valid_until: 'до',
    card_design_label: 'Дизайн',
    change_label: 'Изменить',
    account_activity_month: 'Активность счёта за месяц',
    operations_short: 'оп.',
    spent_label: 'расходов',
    account_balance_label: 'Баланс счёта',
    design_action: 'Дизайн',
    freeze_card: 'Заморозить',
    unfreeze_card: 'Разморозить',
    close_card: 'Закрыть',
    error_boundary_title: 'Что-то пошло не так',
    error_boundary_refresh: 'Обновить страницу',
    analytics_prev_month_suffix: 'к прошлому месяцу',
    api_health_temporarily_unavailable: 'API временно недоступно. Попробуйте через несколько секунд.',
    api_health_status_unavailable: 'Статус API недоступен.',
    api_health_no_connection: 'Нет соединения с API. Проверьте сеть или попробуйте позже.',
    design_subtitle_gold: 'TaxTech',
    design_subtitle_forest: 'Глубокий зелёный',
    design_subtitle_slate: 'Светлый металлик',
    design_subtitle_dark: 'Тёмный минимализм',
    design_subtitle_florence: 'Купол и старый город',
    design_subtitle_venice: 'Каналы и площадь',
    design_subtitle_tuscany_hills: 'Тосканские поля',
    design_subtitle_tuscany_villa: 'Тёплый пейзаж',
    today_label: 'Сегодня',
    yesterday_label: 'Вчера',
    no_new_notifications: 'Новых уведомлений нет',
    demo_pin_unavailable: 'Демо-режим: смена PIN недоступна',
    demo_api_unavailable: 'Демо-режим: API не подключено',
    no_card_for_design_change: 'Нет карты для смены дизайна',
    card_design_update_failed: 'Не удалось обновить дизайн',
    card_design_updated: 'Дизайн карты обновлён',
    card_issue_failed: 'Не удалось выпустить карту',
    new_card_issued: 'Новая карта выпущена',
    card_short_label: 'Карта',
    confirm_pin: 'Подтвердить PIN',
    pin_mismatch: 'PIN-коды не совпадают',
    choose_style_then_issue: 'Выберите стиль, затем выпустите виртуальную карту',
    selected_label: 'Выбрано',
    cancel_label: 'Отмена',
    period_week_short: 'Н',
    period_month_short: 'М',
    period_year_short: 'Г',
    statement_pdf: 'Выписка PDF',
    copy_success: 'Скопировано',
    copy_failed: 'Не удалось скопировать',
    last_items_badge: 'ПОСЛЕДНИЕ',
    shipping_name_placeholder: 'Фамилия Имя Отчество',
    shipping_address_placeholder: 'г. Киев, ул. Крещатик 1, кв. 5',
    order_items_suffix: 'поз.',
    due_prefix: 'до',
    passwords_do_not_match: 'Пароли не совпадают',
    forgot_password_contact_support: 'Обратитесь в поддержку для восстановления пароля',
    full_name_placeholder: 'Иван Петров',
    data_load_failed: 'Не удалось загрузить данные.',
    active_cards_metric: 'Активные карты',
    cardholder_label: 'Cardholder',
    valid_label: 'Valid',
    transfer_placeholder_card: '4721 •••• •••• ••••',
    transfer_placeholder_account: 'AB-100011',
    filter_all: 'Все',
    filter_income: 'Поступления',
    filter_outcome: 'Расходы',
    notifications_center: 'Уведомления',
    balance_history_title: 'Динамика баланса',
    achievements_title: 'Достижения',
    achievements_progress: 'выполнено',
    insights_title: 'Аналитика',
    tx_note_label: 'Заметка',
    tx_note_placeholder: 'Добавить заметку...',
    tx_note_saved: 'Заметка сохранена',
    top_recipients_title: 'Частые получатели',
    mark_all_read: 'Прочитать все',
    sent_label: 'переводов',
    sort_newest: 'Новые',
    sort_oldest: 'Старые',
    sort_amount: 'Сумма',
    dk_search: 'Поиск и команды',
    dk_search_ph: 'Найти страницу, действие или операцию…',
    dk_group_go: 'Перейти',
    dk_group_actions: 'Действия',
    dk_group_tx: 'Операции',
    dk_no_results: 'Ничего не найдено',
    dk_collapse: 'Свернуть меню',
    dk_expand: 'Развернуть меню',
    dk_copy_account: 'Скопировать номер счёта',
    dk_copied: 'Номер счёта скопирован',
    dk_days_short: 'д',
    dk_this_month: 'за месяц',
    dk_hide_balance: 'Скрыть баланс',
    dk_show_balance: 'Показать баланс',
    dk_total: 'Итого',
    dk_to_navigate: 'навигация',
    dk_to_open: 'открыть',
    dk_to_close: 'закрыть',
    dk_menu: 'Меню',
    dk_history_chart: 'Динамика баланса',
    dk_open: 'Открыть',
    dk_cat_payment: 'Оплаты',
    dk_cat_savings: 'Накопления',
    dk_cat_marketplace: 'Магазин',
    dk_cat_marketplace_invoice: 'Счета магазина',
    dk_cat_donation: 'Донаты',
    dk_cat_credit: 'Кредиты',
    dk_cat_topup: 'Пополнения',
    dk_cat_other: 'Другое',
    dk_login_title: 'Учебный банк для виртуальных финансов',
    dk_login_p1: 'Карты, переводы и депозиты — в токенах TAX',
    dk_login_p2: 'Антифрод и 3-D Secure, как в настоящем банке',
    dk_login_p3: 'Никаких реальных денег: всё для учёбы и исследований',
  },
} as const;

export type TranslationKey = keyof typeof translations.uk;

export function readSelectedCardIndex(): number {
  try {
    const raw = localStorage.getItem(CARD_INDEX_STORAGE_KEY);
    const n = Number(raw);
    return Number.isFinite(n) && n >= 0 ? Math.floor(n) : 0;
  } catch {
    return 0;
  }
}

export function persistSelectedCardIndex(idx: number) {
  try {
    localStorage.setItem(CARD_INDEX_STORAGE_KEY, String(Math.max(0, Math.floor(idx))));
  } catch {
    // ignore storage errors (private mode / quota)
  }
}

export function getToken(): string {
  return localStorage.getItem('army_bank_token') || '';
}

export function clearToken() {
  localStorage.removeItem('army_bank_token');
  localStorage.removeItem('arm_cart');
}

export async function apiRequest<T>(url: string, options: RequestInit = {}): Promise<T> {
  const token = getToken();
  const headers = new Headers(options.headers || {});
  headers.set('Content-Type', 'application/json');
  if (token) headers.set('Authorization', `Bearer ${token}`);

  const response = await fetch(apiUrl(url), { ...options, headers });
  const refreshed = response.headers.get('X-Refresh-Token');
  if (refreshed) localStorage.setItem('army_bank_token', refreshed);

  let payload: Record<string, unknown> = {};
  try {
    const raw = await response.text();
    payload = raw ? JSON.parse(raw) as Record<string, unknown> : {};
  } catch {
    payload = {};
  }

  if (!response.ok || payload.ok === false) {
    const msg = String(payload.error_local || payload.error || payload.message || translations[getStoredLanguage()].request_error);
    const err = new Error(msg) as Error & { status?: number };
    err.status = response.status;
    throw err;
  }
  return ((payload.data ?? payload) as T);
}

export function getProfilePhoto(): string {
  try {
    return localStorage.getItem(PROFILE_PHOTO_STORAGE_KEY) || '';
  } catch {
    return '';
  }
}

export function setProfilePhoto(value: string) {
  try {
    if (value) localStorage.setItem(PROFILE_PHOTO_STORAGE_KEY, value);
    else localStorage.removeItem(PROFILE_PHOTO_STORAGE_KEY);
  } catch {
    // ignore storage errors
  }
}

export function getStoredLanguage(): AppLang {
  return initialLandingLang();
}

export function setStoredLanguage(value: AppLang) {
  saveLandingLang(value);
}

export function markAppContinuation() {
  try {
    localStorage.setItem(APP_CONTINUATION_STORAGE_KEY, String(Date.now()));
  } catch {
    // ignore storage errors
  }
}

export function openPdfBlobInNewTab(blob: Blob, fallbackFileName: string, toast?: (msg: string) => void) {
  markAppContinuation();
  const blobUrl = URL.createObjectURL(blob);
  const popup = window.open(blobUrl, '_blank', 'noopener,noreferrer');
  if (popup) {
    window.setTimeout(() => URL.revokeObjectURL(blobUrl), 60_000);
    return;
  }

  // Fallback for popup blockers.
  const a = document.createElement('a');
  a.href = blobUrl;
  a.target = '_blank';
  a.rel = 'noopener noreferrer';
  a.download = fallbackFileName;
  document.body.appendChild(a);
  a.click();
  a.remove();
  window.setTimeout(() => URL.revokeObjectURL(blobUrl), 5_000);
  if (toast) toast(translations[getStoredLanguage()].receipt_opened);
}

export function useWindowWidth() {
  const [w, setW] = useState(() => window.innerWidth);
  useEffect(() => {
    const handler = () => setW(window.innerWidth);
    window.addEventListener('resize', handler);
    return () => window.removeEventListener('resize', handler);
  }, []);
  return w;
}

// ─── Premium card ─────────────────────────────────────────────
export type CardVariant =
  | 'gold'
  | 'emerald'
  | 'platinum'
  | 'obsidian'
  | 'florence'
  | 'tuscany_hills'
  | 'venice'
  | 'tuscany_villa'
  | 'roma_aureus'
  | 'roma_purpura'
  | 'roma_marmor'
  | 'roma_colosseum'
  | 'roma_spqr'
  | 'roma_pantheon'
  | 'roma_aqueduct'
  | 'roma_forum'
  | 'roma_colosseum_night';

export interface CardData {
  variant: CardVariant;
  design?: string;
  number: string;
  name: string;
  expiry: string;
  type?: string;
  status?: string;
  limit?: string;
  used?: string;
}

export const DESIGN_TO_VARIANT: Record<string, CardVariant> = {
  gold: 'gold',
  navy: 'obsidian',
  forest: 'emerald',
  rose: 'platinum',
  slate: 'platinum',
  camo: 'emerald',
  dark: 'obsidian',
  florence: 'florence',
  tuscany_hills: 'tuscany_hills',
  venice: 'venice',
  tuscany_villa: 'tuscany_villa',
  roma_aureus: 'roma_aureus',
  roma_purpura: 'roma_purpura',
  roma_marmor: 'roma_marmor',
  roma_colosseum: 'roma_colosseum',
  roma_spqr: 'roma_spqr',
  roma_pantheon: 'roma_pantheon',
  roma_aqueduct: 'roma_aqueduct',
  roma_forum: 'roma_forum',
  roma_colosseum_night: 'roma_colosseum_night',
};


export const photoVariant = (image: string, light = false) => ({
  bg: light ? '#ece8df' : '#1a120c', image,
  text: light ? '#1d1810' : '#ffffff', muted: light ? 'rgba(29,24,16,0.62)' : 'rgba(255,255,255,0.72)',
  shimmer: 'transparent',
  overlay: light
    ? 'linear-gradient(180deg, rgba(255,255,255,0.15) 0%, rgba(255,255,255,0) 40%, rgba(255,255,255,0.25) 100%)'
    : 'linear-gradient(180deg, rgba(0,0,0,0.42) 0%, rgba(0,0,0,0.05) 38%, rgba(0,0,0,0.12) 58%, rgba(0,0,0,0.72) 100%)',
  numberPlate: light ? 'rgba(255,255,255,0.4)' : 'rgba(0,0,0,0.22)',
  bottomPlate: light ? 'rgba(255,255,255,0.4)' : 'rgba(0,0,0,0.22)',
  badgePlate: light ? 'rgba(255,255,255,0.4)' : 'rgba(0,0,0,0.22)',
});

export const CARD_VARIANTS: Record<CardVariant, {
  bg: string;
  text: string;
  muted: string;
  shimmer: string;
  overlay: string;
  image?: string;
  numberPlate: string;
  bottomPlate: string;
  badgePlate: string;
}> = {
  gold: {
    bg: 'radial-gradient(120% 90% at 85% 0%, #2b2417 0%, #0e0c09 55%, #070605 100%)',
    text: '#f4e6c3', muted: 'rgba(244,230,195, 0.5)',
    shimmer: 'transparent',
    overlay: 'transparent',
    numberPlate: 'rgba(255,255,255, 0.1)',
    bottomPlate: 'rgba(255,255,255, 0.1)',
    badgePlate: 'rgba(255,255,255, 0.1)',
  },
  emerald: {
    bg: '#d9d9d9',
    text: '#000000', muted: 'rgba(0,0,0, 0.55)',
    shimmer: 'transparent',
    overlay: 'transparent',
    numberPlate: 'rgba(0,0,0, 0.06)',
    bottomPlate: 'rgba(0,0,0, 0.06)',
    badgePlate: 'rgba(0,0,0, 0.06)',
  },
  platinum: {
    bg: '#2b2b2b',
    text: '#ffffff', muted: 'rgba(255,255,255, 0.55)',
    shimmer: 'transparent',
    overlay: 'transparent',
    numberPlate: 'rgba(255,255,255, 0.1)',
    bottomPlate: 'rgba(255,255,255, 0.1)',
    badgePlate: 'rgba(255,255,255, 0.1)',
  },
  obsidian: {
    bg: 'linear-gradient(135deg, #2a2a2c 0%, #111112 55%, #050505 100%)',
    text: '#ffffff', muted: 'rgba(255,255,255, 0.55)',
    shimmer: 'transparent',
    overlay: 'transparent',
    numberPlate: 'rgba(255,255,255, 0.1)',
    bottomPlate: 'rgba(255,255,255, 0.1)',
    badgePlate: 'rgba(255,255,255, 0.1)',
  },
  florence: {
    bg: '#8f8f8f',
    text: '#000000', muted: 'rgba(0,0,0, 0.55)',
    shimmer: 'transparent',
    overlay: 'transparent',
    numberPlate: 'rgba(0,0,0, 0.06)',
    bottomPlate: 'rgba(0,0,0, 0.06)',
    badgePlate: 'rgba(0,0,0, 0.06)',
  },
  tuscany_hills: {
    bg: '#161616',
    text: '#ffffff', muted: 'rgba(255,255,255, 0.55)',
    shimmer: 'transparent',
    overlay: 'transparent',
    numberPlate: 'rgba(255,255,255, 0.1)',
    bottomPlate: 'rgba(255,255,255, 0.1)',
    badgePlate: 'rgba(255,255,255, 0.1)',
  },
  venice: {
    bg: '#5c5c5c',
    text: '#ffffff', muted: 'rgba(255,255,255, 0.55)',
    shimmer: 'transparent',
    overlay: 'transparent',
    numberPlate: 'rgba(255,255,255, 0.1)',
    bottomPlate: 'rgba(255,255,255, 0.1)',
    badgePlate: 'rgba(255,255,255, 0.1)',
  },
  roma_aureus: photoVariant('/cards/roma-forum.webp'),
  roma_purpura: photoVariant('/cards/roma-pantheon.webp'),
  roma_marmor: photoVariant('/cards/roma-marble.webp', true),
  roma_colosseum: photoVariant('/cards/roma-colosseum.webp'),
  roma_spqr: photoVariant('/cards/roma-colosseum-night.webp'),
  roma_pantheon: photoVariant('/cards/roma-pantheon.webp'),
  roma_aqueduct: photoVariant('/cards/roma-aqueduct.webp'),
  roma_forum: photoVariant('/cards/roma-forum.webp'),
  roma_colosseum_night: photoVariant('/cards/roma-colosseum-night.webp'),
  tuscany_villa: {
    bg: '#bdbdbd',
    text: '#000000', muted: 'rgba(0,0,0, 0.55)',
    shimmer: 'transparent',
    overlay: 'transparent',
    numberPlate: 'rgba(0,0,0, 0.06)',
    bottomPlate: 'rgba(0,0,0, 0.06)',
    badgePlate: 'rgba(0,0,0, 0.06)',
  },
};

export type CardDesignOption = {
  design: string;
  variant: CardVariant;
  title: string;
  subtitleKey?: TranslationKey;
  subtitle?: string;
};

// Achievement titles come from the server in Ukrainian; the app shows them in the chosen language by id.
export const ACH_TITLES: Record<string, [string, string]> = {
  first_tx: ['Перша операція', 'First transaction'],
  tx_10: ['10 операцій', '10 transactions'],
  tx_50: ['50 операцій', '50 transactions'],
  first_donate: ['Перший донат', 'First donation'],
  donate_1k: ['Донат 1 000 TAX', 'Donated 1,000 TAX'],
  donate_10k: ['Меценат', 'Patron'],
  first_goal: ['Перша ціль', 'First goal'],
  goals_3: ['Три цілі', 'Three goals'],
  saver_1k: ['Накопичувач', 'Saver'],
  saver_10k: ['Великий заощаджувач', 'Big saver'],
  family: ['Близькі поруч', 'Close ones nearby'],
  transfer_5: ['Активний', 'Active sender'],
};
export const achTitle = (a: { id: string; title: string }) => (ACH_TITLES[a.id] ? tr(...ACH_TITLES[a.id]) : a.title);

// English names of the card designs (the list below keeps the Ukrainian ones); shown through tr().
export const DESIGN_TITLE_EN: Record<string, string> = {
  'Колізей': 'Colosseum', 'Колізей уночі': 'Colosseum at night', 'Пантеон': 'Pantheon', 'Форум': 'Forum', 'Акведук': 'Aqueduct',
  'Мармур': 'Marble', 'Аурей': 'Aureus', 'Папір': 'Paper', 'Попіл': 'Ash', 'Графіт': 'Graphite', 'Чорний': 'Black', 'Сталь': 'Steel', 'Туман': 'Mist',
  'Вугілля': 'Charcoal', 'Срібло': 'Silver',
};

export const CARD_DESIGN_OPTIONS: CardDesignOption[] = [
  { design: 'roma_colosseum', variant: 'roma_colosseum', title: 'Колізей', subtitle: 'Фото: Wilfredor · CC0' },
  { design: 'roma_colosseum_night', variant: 'roma_colosseum_night', title: 'Колізей уночі', subtitle: 'Фото: John Samuel · CC BY-SA 4.0' },
  { design: 'roma_pantheon', variant: 'roma_pantheon', title: 'Пантеон', subtitle: 'Фото: Nhartmannphotos · CC BY-SA 4.0' },
  { design: 'roma_forum', variant: 'roma_forum', title: 'Форум', subtitle: 'Храм Сатурна · фото: Nicholas Hartmann · CC BY-SA 4.0' },
  { design: 'roma_aqueduct', variant: 'roma_aqueduct', title: 'Акведук', subtitle: 'Аква Клавдія · фото: Mario2912 · CC BY-SA 4.0' },
  { design: 'roma_marmor', variant: 'roma_marmor', title: 'Мармур', subtitle: 'Каррара · фото: Solarence · CC BY-SA 4.0' },
  { design: 'gold', variant: 'gold', title: 'Аурей', subtitleKey: 'design_subtitle_gold' },
  { design: 'forest', variant: 'emerald', title: 'Попіл', subtitleKey: 'design_subtitle_forest' },
  { design: 'slate', variant: 'platinum', title: 'Графіт', subtitleKey: 'design_subtitle_slate' },
  { design: 'dark', variant: 'obsidian', title: 'Чорний', subtitleKey: 'design_subtitle_dark' },
  { design: 'florence', variant: 'florence', title: 'Сталь', subtitleKey: 'design_subtitle_florence' },
  { design: 'venice', variant: 'venice', title: 'Туман', subtitleKey: 'design_subtitle_venice' },
  { design: 'tuscany_hills', variant: 'tuscany_hills', title: 'Вугілля', subtitleKey: 'design_subtitle_tuscany_hills' },
  { design: 'tuscany_villa', variant: 'tuscany_villa', title: 'Срібло', subtitleKey: 'design_subtitle_tuscany_villa' },
];
export function fmtDateLabel(iso: string, lang: AppLang = getStoredLanguage()): string {
  const tt = translations[lang];
  const locale = localeForLang(lang);
  if (!iso) return '—';
  const d = new Date(iso.slice(0, 10) + 'T00:00:00');
  if (isNaN(d.getTime())) return iso.slice(0, 10) || '—';
  const today = new Date(); today.setHours(0, 0, 0, 0);
  const yest = new Date(today); yest.setDate(today.getDate() - 1);
  if (d >= today) return tt.today_label;
  if (d >= yest) return tt.yesterday_label;
  return d.toLocaleDateString(locale, { day: 'numeric', month: 'long' });
}
export function fmtTime(iso: string, lang: AppLang = getStoredLanguage()): string {
  const locale = localeForLang(lang);
  if (!iso) return '—';
  const d = new Date(iso);
  if (isNaN(d.getTime())) return iso.slice(11, 16) || '—';
  return d.toLocaleTimeString(locale, { hour: '2-digit', minute: '2-digit' });
}
export function apiCardToData(c: CardInfo, holderFallback = 'ARMY BANK'): CardData & { id: number; type: string; limit: string; used: string; statusRaw: string; cardTypeRaw: string; balance: number; isPrimary: boolean } {
  const tt = translations[getStoredLanguage()];
  const normalizedDesign = String(c.design || 'gold').toLowerCase();
  return {
    id: c.id,
    design: normalizedDesign,
    variant: DESIGN_TO_VARIANT[normalizedDesign] ?? 'gold',
    number: String(c.masked_number || '').slice(-4) || '0000',
    name: (holderFallback !== 'ARMY BANK' ? holderFallback : (c.holder_name || holderFallback)).toUpperCase().slice(0, 26),
    expiry: c.expiry_display || '--/--',
    type: c.card_type === 'virtual' ? tt.card_virtual : tt.card_physical,
    status: c.status === 'active' ? tt.card_active_status : c.status === 'blocked' ? tt.card_frozen_status : tt.card_closed,
    statusRaw: c.status,
    cardTypeRaw: c.card_type,
    limit: '—',
    used: '—',
    balance: c.display_balance ?? 0,
    isPrimary: c.is_primary ?? false,
  };
}

// Рубашка картки: стрічка, CVV і номер у скляних чипах, дійсна до та власник. Розкладка потоком, без відсотків
export function CardBack({ bg, image, expiry, name, last4, revealed, toast }: {
  bg: string; image?: string; expiry: string; name: string; last4: string;
  revealed: { cvv: string; card_number: string } | null | undefined; toast: (m: string) => void;
}) {
  const mono = '"SF Mono", ui-monospace, Menlo, monospace';
  const copy = (value: string | undefined, msg: string) => (e: React.MouseEvent) => {
    e.stopPropagation();
    if (value) navigator.clipboard.writeText(value).then(() => toast(msg)).catch(() => {});
  };
  const chip: React.CSSProperties = {
    display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 8, height: 32, padding: '0 11px',
    background: 'rgba(255,255,255,0.12)', border: '1px solid rgba(255,255,255,0.14)', borderRadius: 10,
    color: '#fff', fontFamily: mono, fontWeight: 700, cursor: revealed ? 'pointer' : 'default',
  };
  const cap: React.CSSProperties = { fontSize: 8.5, color: 'rgba(255,255,255,0.5)', letterSpacing: 1, textTransform: 'uppercase' };
  const copyIcon = <svg width="11" height="11" viewBox="0 0 24 24" fill="none" aria-hidden="true"><rect x="9" y="9" width="11" height="11" rx="2" stroke="rgba(255,255,255,0.65)" strokeWidth="2" /><path d="M5 15V5a2 2 0 012-2h10" stroke="rgba(255,255,255,0.65)" strokeWidth="2" /></svg>;
  const number = revealed ? revealed.card_number.replace(/\s/g, '').replace(/(.{4})/g, '$1 ').trim() : `•••• •••• •••• ${last4}`;
  return (
    <div style={{
      position: 'absolute', inset: 0, backfaceVisibility: 'hidden', WebkitBackfaceVisibility: 'hidden',
      transform: 'rotateY(180deg)', borderRadius: 22, overflow: 'hidden', background: bg,
      boxShadow: '0 20px 40px -12px rgba(0,0,0,0.55)', display: 'flex', flexDirection: 'column',
    }}>
      {image && <div style={{ position: 'absolute', inset: 0, backgroundImage: `url(${image})`, backgroundSize: 'cover', backgroundPosition: 'center', filter: 'brightness(0.3)', transform: 'scale(1.04)' }} />}
      <div style={{ position: 'absolute', inset: 0, background: 'rgba(0,0,0,0.6)' }} />
      <div style={{ position: 'relative', height: '15%', minHeight: 22, marginTop: '7%', background: 'linear-gradient(180deg, #202022, #0c0c0d)', boxShadow: '0 1px 0 rgba(255,255,255,0.06)', display: 'flex', alignItems: 'center', justifyContent: 'flex-end', padding: '0 14px' }}><span style={{ ...cap, fontSize: 9 }}>{tr('↩ закрити', '↩ close')}</span></div>
      <div style={{ position: 'relative', flex: 1, minHeight: 0, padding: '9px 16px 11px', display: 'flex', flexDirection: 'column', justifyContent: 'space-between' }}>
        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 12 }}>
          <span style={cap}>CVV2</span>
          <button onClick={copy(revealed?.cvv, tr('CVV скопійовано ✓', 'CVV copied ✓'))} style={{ ...chip, width: 84, flexShrink: 0, border: '1px solid rgba(255,255,255,0.14)' }}>
            <span style={{ fontSize: 14, letterSpacing: 3 }}>{revealed?.cvv || '•••'}</span>{revealed && copyIcon}
          </button>
        </div>
        <div>
          <div style={{ ...cap, marginBottom: 4 }}>{tr('Номер картки', 'Card number')}</div>
          <button onClick={copy(revealed?.card_number.replace(/\s/g, ''), tr('Номер скопійовано ✓', 'Number copied ✓'))} style={{ ...chip, width: '100%' }}>
            <span style={{ fontSize: 13, letterSpacing: 1.6, whiteSpace: 'nowrap' }}>{number}</span>{revealed && copyIcon}
          </button>
        </div>
        <div style={{ display: 'flex', alignItems: 'flex-end', gap: 16 }}>
          <div><div style={cap}>{tr('Дійсна до', 'Valid until')}</div><div style={{ fontFamily: mono, fontSize: 12, fontWeight: 700, color: '#fff', marginTop: 2 }}>{expiry}</div></div>
          <div style={{ flex: 1, minWidth: 0 }}><div style={cap}>{tr('Власник', 'Holder')}</div><div style={{ fontSize: 11, fontWeight: 700, color: '#fff', marginTop: 2, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{name}</div></div>
        </div>
      </div>
    </div>
  );
}

export const CARD_GRAIN = `url("data:image/svg+xml;utf8,${encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="180" height="180"><filter id="n"><feTurbulence type="fractalNoise" baseFrequency=".9" numOctaves="2" stitchTiles="stitch"/><feColorMatrix values="0 0 0 0 .5  0 0 0 0 .5  0 0 0 0 .5  0 0 0 1.1 -.2"/></filter><rect width="180" height="180" filter="url(#n)"/></svg>')}")`;

export function PremiumCard({ variant, number, name, expiry, type, style = {}, balance, isPrimary }: CardData & { style?: React.CSSProperties; balance?: number; isPrimary?: boolean }) {
  const v = CARD_VARIANTS[variant] ?? CARD_VARIANTS.gold;
  const tt = translations[getStoredLanguage()];
  const patId = `g-${variant}`;
  const hasPhoto = Boolean(v.image);
  const hex = v.text.replace('#', '');
  const lightText = hex.length === 6 && (parseInt(hex.slice(0, 2), 16) * 299 + parseInt(hex.slice(2, 4), 16) * 587 + parseInt(hex.slice(4, 6), 16) * 114) / 1000 > 150;
  const titleShadow = hasPhoto ? '0 1px 3px rgba(0,0,0, 0.62)' : lightText ? '0 1px 1px rgba(0,0,0, 0.5)' : '0 1px 1px rgba(0,0,0, 0.2)';
  return (
    <div style={{
      position: 'relative', aspectRatio: '1.586 / 1', borderRadius: 22, containerType: 'inline-size',
      background: v.bg,
      boxShadow: `0 20px 40px -12px rgba(0,0,0, 0.55), 0 6px 16px -8px rgba(0,0,0, 0.4), inset 0 0 0 1px ${lightText && !hasPhoto ? 'rgba(220,193,149, 0.3)' : 'rgba(255,255,255, 0.12)'}`,
      color: v.text, overflow: 'hidden',
      fontFamily: '"SF Pro Display", -apple-system, system-ui',
      ...style,
    }}>
      <div style={{ position: 'absolute', inset: 0, background: v.bg }} />
      {v.image && (
        <div style={{
          position: 'absolute',
          inset: 0,
          backgroundImage: `url(${v.image})`,
          backgroundSize: 'cover',
          backgroundPosition: 'center',
          transform: 'scale(1.03)',
          filter: 'saturate(1.02) contrast(1.01)',
        }} />
      )}
      <div style={{ position: 'absolute', inset: 0, background: v.overlay }} />
      {!hasPhoto && (
        <svg aria-hidden viewBox="0 0 100 100" style={{ position: 'absolute', right: '-16%', top: '-46%', width: '92%', pointerEvents: 'none', opacity: lightText ? 0.34 : 0.14 }}>
          <path d={CARD_ROSETTE} fill="none" stroke={lightText ? '#c7a46f' : '#000'} strokeWidth=".26" />
          <circle cx="50" cy="50" r="47.5" fill="none" stroke={lightText ? '#c7a46f' : '#000'} strokeWidth=".3" />
        </svg>
      )}
      <div aria-hidden style={{ position: 'absolute', inset: 0, backgroundImage: CARD_GRAIN, backgroundSize: '180px 180px', opacity: hasPhoto ? 0.16 : 0.22, mixBlendMode: 'overlay', pointerEvents: 'none' }} />
      <div aria-hidden style={{ position: 'absolute', inset: 0, background: 'linear-gradient(118deg, rgba(255,255,255,0.22) 0%, rgba(255,255,255,0.06) 26%, rgba(255,255,255,0) 44%, rgba(255,255,255,0) 66%, rgba(255,255,255,0.08) 100%)', mixBlendMode: lightText ? 'soft-light' : 'overlay', pointerEvents: 'none' }} />
      <div aria-hidden style={{ position: 'absolute', inset: 0, borderRadius: 'inherit', boxShadow: 'inset 0 1px 0 rgba(255,255,255,0.4), inset 1px 0 0 rgba(255,255,255,0.14), inset 0 -1px 0 rgba(0,0,0,0.45), inset -1px 0 0 rgba(0,0,0,0.25)', pointerEvents: 'none', zIndex: 3 }} />
      <svg aria-hidden viewBox="0 0 44 34" style={{ position: 'absolute', left: '8%', top: '30%', width: '13%', filter: 'drop-shadow(0 1px 1.5px rgba(0,0,0,0.45))' }}>
        <defs>
          <linearGradient id={`${patId}-chip`} x1="0" y1="0" x2="1" y2="1">
            <stop offset="0" stopColor="#f7e7b4" /><stop offset=".35" stopColor="#d3ac55" /><stop offset=".62" stopColor="#f0d58e" /><stop offset="1" stopColor="#a47f33" />
          </linearGradient>
        </defs>
        <rect x=".5" y=".5" width="43" height="33" rx="6" fill={`url(#${patId}-chip)`} stroke="rgba(70,45,5,0.55)" />
        <g fill="none" stroke="rgba(70,45,5,0.55)" strokeWidth=".9">
          <path d="M.5 12h12.5q4 0 4 5t-4 5H.5M43.5 12H31q-4 0-4 5t4 5h12.5M17 .5v8.5M27 .5v8.5M17 33.5V25M27 33.5V25M17 9h10v16H17z" />
        </g>
      </svg>
      <div style={{ position: 'absolute', inset: 0, background: v.shimmer, pointerEvents: 'none' }} />
      <div style={{ position: 'absolute', inset: 0, padding: 'clamp(14px, 6.4cqw, 26px)', display: 'flex', flexDirection: 'column', justifyContent: 'space-between' }}>
        <div style={{ display: 'flex', alignItems: 'flex-start', justifyContent: 'space-between' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
            <span aria-hidden style={{ width: 'clamp(20px, 7cqw, 30px)', height: 'clamp(20px, 7cqw, 30px)', color: v.text, display: 'inline-grid' }} dangerouslySetInnerHTML={{ __html: markSvg.replace('<svg ', '<svg style="width:100%;height:100%" ') }} />
            <span style={{ fontFamily: DISPLAY, fontSize: 'max(14px, 4.4cqw)', fontWeight: 500, letterSpacing: 0.5, textShadow: titleShadow }}>
              Tax<span style={{ fontWeight: 300 }}>Tech</span>
            </span>
          </div>
          <svg aria-hidden viewBox="0 0 24 24" style={{ width: 'clamp(16px, 5.4cqw, 24px)', height: 'clamp(16px, 5.4cqw, 24px)', fill: 'none', stroke: v.text, strokeWidth: 1.7, strokeLinecap: 'round', opacity: 0.8, filter: lightText ? 'drop-shadow(0 1px 2px rgba(0,0,0,0.4))' : undefined }}><path d="M8.5 7.5a6 6 0 0 1 0 9M12 5a9.5 9.5 0 0 1 0 14M15.5 2.5a13 13 0 0 1 0 19" /></svg>
        </div>
        <div style={{
          fontFamily: '"SF Mono", monospace', fontSize: 'clamp(15px, 5.6cqw, 26px)', fontWeight: 600, letterSpacing: 1.5,
          color: v.text, textShadow: lightText ? '0 -1px 0 rgba(0,0,0,0.55), 0 1px 0 rgba(255,255,255,0.28), 0 2px 6px rgba(0,0,0,0.35)' : '0 1px 0 rgba(255,255,255,0.55), 0 -1px 0 rgba(0,0,0,0.22)',
          display: 'flex', gap: 'clamp(8px, 3.6cqw, 18px)', alignItems: 'center', marginBottom: -8,
          padding: 0,
          background: 'transparent',
        }}>
          <span style={{ color: v.muted }}>••••</span>
          <span style={{ color: v.muted }}>••••</span>
          <span style={{ color: v.muted }}>••••</span>
          <span>{number}</span>
        </div>
        <div style={{
          display: 'flex', alignItems: 'flex-end', justifyContent: 'space-between',
          padding: 0,
          background: 'transparent',
        }}>
          <div>
            <div style={{ fontFamily: DISPLAY, fontSize: 'max(12px, 3.5cqw)', fontWeight: 500, letterSpacing: '0.14em', textShadow: titleShadow }}>{name}</div>
          </div>
          <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
            <div style={{ textAlign: 'right' }}>
              <div style={{ fontSize: 'max(12px, 3.6cqw)', fontWeight: 600, fontFamily: '"SF Mono", monospace', textShadow: titleShadow }}>{expiry}</div>
            </div>
            <div style={{ position: 'relative', width: 34, height: 22 }}>
              <div style={{ position: 'absolute', left: 0, top: 0, width: 22, height: 22, borderRadius: '50%', background: '#343434' }} />
              <div style={{ position: 'absolute', right: 0, top: 0, width: 22, height: 22, borderRadius: '50%', background: '#a7a7a7', mixBlendMode: 'multiply' }} />
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}

// ── Гравійований медальйон: розетка гільйошу, подвійне кільце, мікрошкала ──
export function rosettePaths(curves: number, lobes: number, depth: number, second: number, r: number, steps = 96): string[] {
  const out: string[] = [];
  for (let k = 0; k < curves; k++) {
    const phase = (k / curves) * Math.PI * 2;
    let d = '';
    for (let i = 0; i <= steps; i++) {
      const t = (i / steps) * Math.PI * 2;
      const rr = r * (1 - depth - second + depth * Math.cos(lobes * t + phase) + second * Math.cos((lobes * 2) * t - phase));
      d += (i ? 'L' : 'M') + (50 + rr * Math.cos(t)).toFixed(1) + ' ' + (50 + rr * Math.sin(t)).toFixed(1);
    }
    out.push(d);
  }
  return out;
}
export const CARD_ROSETTE = rosettePaths(22, 7, 0.22, 0.07, 46, 100).join('');
