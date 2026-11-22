/// Strings that were still English in core flows (checkout section titles, password
/// strength, product page rows, star labels, rewards status, become-seller perks,
/// API error copy, empty/error titles, shared accessibility labels).
///
/// Same rules as the other l10n tables: key → [English, Bangla], `{name}`
/// placeholders, keys unique across every table (`test/strings_test.dart`).
/// Several entries are looked up by their ENGLISH text (`context.trText` /
/// `Strings.text`), e.g. the data tables in the models.
const Map<String, List<String>> kStringsGaps = {
  // ── API / session errors (shown by ApiException, which has no BuildContext)
  'g.err.session_expired': [
    'Your session expired. Please sign in again.',
    'আপনার সেশন শেষ হয়ে গেছে। আবার সাইন ইন করুন।',
  ],
  'g.err.timeout': ['The connection timed out. Please try again.', 'সংযোগে সময় শেষ হয়ে গেছে। আবার চেষ্টা করুন।'],
  'g.err.offline': [
    'You appear to be offline. Check your connection and try again.',
    'আপনি অফলাইনে আছেন বলে মনে হচ্ছে। সংযোগ দেখে আবার চেষ্টা করুন।',
  ],
  'g.err.generic': ['Something went wrong. Please try again.', 'কিছু একটা ভুল হয়েছে। আবার চেষ্টা করুন।'],
  'g.err.signin_continue': ['Please sign in to continue.', 'চালিয়ে যেতে সাইন ইন করুন।'],
  'g.err.forbidden': ['You don\'t have access to this.', 'এটি দেখার অনুমতি আপনার নেই।'],
  'g.err.notfound': ['We couldn\'t find what you were looking for.', 'আপনি যা খুঁজছেন তা পাওয়া যায়নি।'],
  'g.err.toomany': [
    'Too many attempts. Please wait a moment and try again.',
    'অনেকবার চেষ্টা করা হয়েছে। একটু অপেক্ষা করে আবার চেষ্টা করুন।',
  ],
  'g.err.busy': [
    'Our servers are busy right now. Please try again in a moment.',
    'আমাদের সার্ভার এখন ব্যস্ত। একটু পরে আবার চেষ্টা করুন।',
  ],
  'g.err.signin_again': ['Please sign in again to continue.', 'চালিয়ে যেতে আবার সাইন ইন করুন।'],
  'g.err.bad_credentials': ['That phone/email or password is not right.', 'ফোন/ইমেইল বা পাসওয়ার্ড সঠিক নয়।'],
  'g.err.request_failed': ['Request failed', 'অনুরোধ ব্যর্থ হয়েছে'],
  'g.err.signin_failed': ['Sign in failed. Please try again.', 'সাইন ইন ব্যর্থ হয়েছে। আবার চেষ্টা করুন।'],
  'g.err.payment_page': ['We could not open the payment page.', 'পেমেন্ট পেজটি খোলা যায়নি।'],
  'g.err.title_busy': ['Servers are busy', 'সার্ভার এখন ব্যস্ত'],
  'g.err.title_off_course': ['Something went off course', 'কিছু একটা ভুল পথে গেছে'],
  'g.err.section': ['Couldn\'t load this section', 'এই অংশটি লোড করা যায়নি'],
  'g.otp.sent_email': ['We sent a verification code to your email', 'আমরা আপনার ইমেইলে একটি ভেরিফিকেশন কোড পাঠিয়েছি'],
  'g.otp.new_code': ['A new code is on its way', 'নতুন কোড পাঠানো হচ্ছে'],

  // ── shared accessibility labels
  'g.a11y.decrease_qty': ['Decrease quantity', 'পরিমাণ কমান'],
  'g.a11y.increase_qty': ['Increase quantity', 'পরিমাণ বাড়ান'],

  // ── fallbacks used when the server sends no name / title (models + repositories)
  'g.fallback.item': ['Item', 'পণ্য'],
  'g.fallback.the_shop': ['the shop', 'দোকান'],
  'g.fallback.notification': ['Notification', 'নোটিফিকেশন'],
  'g.fallback.conversation': ['Conversation', 'কথোপকথন'],
  'g.fallback.support_request': ['Support request', 'সহায়তার অনুরোধ'],
  'g.fallback.support': ['Support', 'সহায়তা'],
  'g.fallback.shop': ['Shop', 'দোকান'],
  'g.fallback.friend': ['Friend', 'বন্ধু'],
  'g.fallback.shopper': ['CartBoat shopper', 'CartBoat ক্রেতা'],
  'g.fallback.order_placed': ['Order placed', 'অর্ডার হয়ে গেছে'],
  'g.fallback.all_products': ['All products', 'সব পণ্য'],
  'g.ticket': ['Ticket {n}', 'টিকিট {n}'],

  // ── checkout
  'g.checkout.contact': ['Contact', 'যোগাযোগ'],
  'g.checkout.delivery': ['Delivery address', 'ডেলিভারি ঠিকানা'],
  'g.checkout.payment': ['Payment', 'পেমেন্ট'],
  'g.checkout.coupon_points': ['Coupon & points', 'কুপন ও পয়েন্ট'],
  'g.checkout.note': ['Order note', 'অর্ডার নোট'],
  'g.checkout.review': ['Review', 'যাচাই করুন'],
  'g.field.name': ['Name', 'নাম'],
  'g.field.address': ['Address', 'ঠিকানা'],
  'g.pay.visa': ['Visa, Mastercard', 'ভিসা, মাস্টারকার্ড'],

  // ── password strength (sign up)
  'g.pw.too_short': ['Too short', 'খুব ছোট'],
  'g.pw.weak': ['Weak', 'দুর্বল'],
  'g.pw.okay': ['Okay', 'মোটামুটি'],
  'g.pw.good': ['Good', 'ভালো'],
  'g.pw.strong': ['Strong', 'শক্তিশালী'],

  // ── product page
  'g.pdp.only_left': ['Only {n} left. Order soon', 'মাত্র {n}টি আছে। দ্রুত অর্ডার করুন'],
  'g.pdp.in_stock': ['In stock, ready to ship', 'স্টকে আছে, পাঠানোর জন্য প্রস্তুত'],
  'g.pdp.delivery': ['Delivery {price} per shop', 'প্রতি দোকানে ডেলিভারি {price}'],
  'g.pdp.combined': ['Combined for items from the same seller', 'একই বিক্রেতার পণ্য একসাথে'],
  'g.pdp.cod': ['Cash on delivery available', 'ক্যাশ অন ডেলিভারি পাওয়া যায়'],
  'g.pdp.or_pay': ['Or pay with mobile banking or card', 'অথবা মোবাইল ব্যাংকিং বা কার্ডে পরিশোধ করুন'],
  'g.price.from': ['from ', 'শুরু '],
  'g.qty': ['Qty {n}', 'পরিমাণ {n}'],

  // ── star ratings
  'g.star.tap': ['Tap a star', 'একটি স্টারে ট্যাপ করুন'],
  'g.star.poor': ['Poor', 'খারাপ'],
  'g.star.fair': ['Fair', 'মোটামুটি'],
  'g.star.good': ['Good', 'ভালো'],
  'g.star.very_good': ['Very good', 'খুব ভালো'],
  'g.star.excellent': ['Excellent', 'চমৎকার'],

  // ── rewards
  'g.rewards.invite': [
    'Join me on CartBoat! Sign up with my code {code} and we both get bonus reward points.',
    'আমার সাথে CartBoat-এ যোগ দিন! আমার কোড {code} দিয়ে সাইন আপ করুন, দুজনেই বোনাস রিওয়ার্ড পয়েন্ট পাব।',
  ],
  'g.rewards.pts': ['+{n} pts', '+{n} পয়েন্ট'],
  'g.rewards.rejected': ['Rejected', 'বাতিল হয়েছে'],
  'g.rewards.in_review': ['In review', 'পর্যালোচনায়'],

  // ── become a seller
  'g.seller.reach': ['Reach more customers', 'আরও বেশি ক্রেতার কাছে পৌঁছান'],
  'g.seller.reach_body': [
    'Your products appear alongside every shop on CartBoat.',
    'CartBoat-এর সব দোকানের পাশে আপনার পণ্যও দেখানো হবে।',
  ],
  'g.seller.inventory': ['Inventory & POS built in', 'ইনভেন্টরি ও POS সহ'],
  'g.seller.inventory_body': [
    'Track stock, variants and in-store sales in one place.',
    'স্টক, ভ্যারিয়েন্ট ও দোকানের বিক্রি এক জায়গায় দেখুন।',
  ],
  'g.seller.orders': ['Orders routed to you', 'অর্ডার সরাসরি আপনার কাছে'],
  'g.seller.orders_body': [
    'Every order for your items lands straight in your dashboard.',
    'আপনার পণ্যের প্রতিটি অর্ডার সরাসরি আপনার ড্যাশবোর্ডে আসে।',
  ],

  // ── support / chat / account
  'g.support.help_order': ['Help with order {n}', 'অর্ডার {n} নিয়ে সহায়তা'],
  'g.chat.today': ['Today', 'আজ'],
  'g.acct.track': ['Track', 'ট্র্যাক'],
};
