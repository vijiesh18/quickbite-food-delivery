import 'models.dart';

/// Sample catalog used by demo mode and by the "Load sample catalog" action
/// in Firebase mode. All names, people and addresses are fictional.

const kDemoPassword = 'demo1234';

const kDemoAccounts = <UserRole, String>{
  UserRole.customer: 'customer@demo.app',
  UserRole.restaurant: 'restaurant@demo.app',
  UserRole.rider: 'rider@demo.app',
};

/// Built-in rider used by the demo auto-simulation.
const kSimRiderId = 'sim_rider';
const kSimRiderName = 'Sameer (auto rider)';
const kSimRiderPhone = '+91 90000 00000';

List<AppUser> seedUsers() => const [
      AppUser(
        id: 'u_customer',
        name: 'Priya Sharma',
        email: 'customer@demo.app',
        phone: '+91 98765 43210',
        role: UserRole.customer,
        favorites: ['f_spice_1', 'f_dosa_1', 'f_sugar_3'],
        addresses: [
          Address(
            id: 'a_home',
            label: 'Home',
            line1: 'Flat 302, Lakeview Apartments',
            line2: 'MG Road, Bengaluru 560001',
            instructions: 'Ring the bell twice',
            latitude: 12.9760,
            longitude: 77.6155,
          ),
          Address(
            id: 'a_work',
            label: 'Work',
            line1: '4th Floor, Prestige Tech Park',
            line2: 'Outer Ring Road, Bengaluru 560103',
            latitude: 12.9417,
            longitude: 77.6942,
          ),
        ],
      ),
      AppUser(
        id: 'u_restaurant',
        name: 'Arjun Mehta',
        email: 'restaurant@demo.app',
        phone: '+91 98450 11223',
        role: UserRole.restaurant,
        restaurantId: 'r_spice',
      ),
      AppUser(
        id: 'u_rider',
        name: 'Ravi Kumar',
        email: 'rider@demo.app',
        phone: '+91 99001 22334',
        role: UserRole.rider,
      ),
    ];

/// [ownerForSpice] lets demo mode give "Spice Route" to the demo restaurant
/// account, while Firebase seeding leaves every restaurant unclaimed.
List<Restaurant> seedRestaurants({String? ownerForSpice = 'u_restaurant'}) => [
      Restaurant(
        id: 'r_spice',
        name: 'Spice Route',
        tagline: 'Slow-cooked biryanis & North Indian curries',
        cuisines: const ['Biryani', 'North Indian', 'Mughlai'],
        rating: 4.6,
        ratingCount: 2140,
        deliveryMinutes: 32,
        deliveryFee: 29,
        distanceKm: 2.1,
        emoji: '🍛',
        color: 0xFFFF8A3D,
        ownerId: ownerForSpice,
        address: '14, Residency Road, Bengaluru',
        latitude: 12.9682,
        longitude: 77.6006,
        offer: '50% OFF up to ₹100',
      ),
      const Restaurant(
        id: 'r_burger',
        name: 'Burger Barn',
        tagline: 'Smash burgers, loaded fries & thick shakes',
        cuisines: ['Burgers', 'American', 'Fast Food'],
        rating: 4.4,
        ratingCount: 3890,
        deliveryMinutes: 25,
        deliveryFee: 19,
        distanceKm: 1.4,
        emoji: '🍔',
        color: 0xFFFFB020,
        address: '88, Church Street, Bengaluru',
        latitude: 12.9751,
        longitude: 77.6047,
        offer: '₹75 OFF above ₹399',
      ),
      const Restaurant(
        id: 'r_pizza',
        name: 'Napoli Slice',
        tagline: 'Wood-fired pizzas, hand-stretched daily',
        cuisines: ['Pizza', 'Italian'],
        rating: 4.5,
        ratingCount: 1720,
        deliveryMinutes: 35,
        deliveryFee: 39,
        distanceKm: 3.2,
        emoji: '🍕',
        color: 0xFFF0533F,
        address: '5, Lavelle Road, Bengaluru',
        latitude: 12.9716,
        longitude: 77.597,
        offer: 'Free delivery above ₹249',
      ),
      const Restaurant(
        id: 'r_wok',
        name: 'Wok Express',
        tagline: 'Fiery Indo-Chinese, straight from the wok',
        cuisines: ['Chinese', 'Asian'],
        rating: 4.2,
        ratingCount: 2680,
        deliveryMinutes: 28,
        deliveryFee: 25,
        distanceKm: 2.6,
        emoji: '🥡',
        color: 0xFFB55DE0,
        address: '21, Brigade Road, Bengaluru',
        latitude: 12.9719,
        longitude: 77.607,
      ),
      const Restaurant(
        id: 'r_tokyo',
        name: 'Tokyo Bento',
        tagline: 'Fresh sushi, ramen and bento boxes',
        cuisines: ['Sushi', 'Japanese'],
        rating: 4.7,
        ratingCount: 860,
        deliveryMinutes: 40,
        deliveryFee: 49,
        distanceKm: 4.8,
        emoji: '🍣',
        color: 0xFF1FB5A8,
        address: '3, Indiranagar 100ft Road, Bengaluru',
        latitude: 12.9719,
        longitude: 77.6412,
        offer: '50% OFF up to ₹100',
      ),
      const Restaurant(
        id: 'r_sugar',
        name: 'Sugar Rush',
        tagline: 'Cakes, waffles & everything sweet',
        cuisines: ['Desserts', 'Bakery', 'Beverages'],
        rating: 4.8,
        ratingCount: 1450,
        deliveryMinutes: 22,
        deliveryFee: 19,
        distanceKm: 1.1,
        emoji: '🍰',
        color: 0xFFF25C9A,
        isPureVeg: true,
        address: '12, Commercial Street, Bengaluru',
        latitude: 12.9822,
        longitude: 77.6078,
      ),
      const Restaurant(
        id: 'r_green',
        name: 'Green Bowl',
        tagline: 'Salads, bowls and protein-packed meals',
        cuisines: ['Healthy', 'Salads', 'Continental'],
        rating: 4.5,
        ratingCount: 990,
        deliveryMinutes: 26,
        deliveryFee: 29,
        distanceKm: 2.3,
        emoji: '🥗',
        color: 0xFF3DBE6C,
        address: '40, Koramangala 5th Block, Bengaluru',
        latitude: 12.9352,
        longitude: 77.6146,
        offer: 'Free delivery above ₹249',
      ),
      const Restaurant(
        id: 'r_dosa',
        name: 'Dosa Corner',
        tagline: 'Crispy dosas & filter coffee since 1998',
        cuisines: ['South Indian', 'Breakfast'],
        rating: 4.6,
        ratingCount: 4210,
        deliveryMinutes: 20,
        deliveryFee: 15,
        distanceKm: 0.9,
        emoji: '🥞',
        color: 0xFF5B7CFA,
        isPureVeg: true,
        address: '7, Malleshwaram 8th Cross, Bengaluru',
        latitude: 13.003,
        longitude: 77.57,
        offer: '₹75 OFF above ₹399',
      ),
    ];

FoodItem _f(
  String rid,
  int n,
  String name,
  String desc,
  double price,
  String cat,
  String emoji, {
  bool veg = true,
  bool popular = false,
  double rating = 4.3,
  int count = 120,
  int cal = 450,
}) =>
    FoodItem(
      id: 'f_${rid.substring(2)}_$n',
      restaurantId: rid,
      name: name,
      description: desc,
      price: price,
      category: cat,
      emoji: emoji,
      color: categoryById(cat).color,
      rating: rating,
      ratingCount: count,
      isVeg: veg,
      isPopular: popular,
      calories: cal,
      protein: _kProtein['f_${rid.substring(2)}_$n'] ?? 0,
    );

/// Estimated grams of protein per portion of each sample dish.
const _kProtein = <String, int>{
  'f_spice_1': 32,
  'f_spice_2': 22,
  'f_spice_3': 30,
  'f_spice_4': 14,
  'f_spice_5': 7,
  'f_spice_6': 4,
  'f_burger_1': 34,
  'f_burger_2': 44,
  'f_burger_3': 22,
  'f_burger_4': 5,
  'f_burger_5': 9,
  'f_burger_6': 30,
  'f_pizza_1': 30,
  'f_pizza_2': 28,
  'f_pizza_3': 40,
  'f_pizza_4': 26,
  'f_pizza_5': 9,
  'f_pizza_6': 7,
  'f_wok_1': 12,
  'f_wok_2': 28,
  'f_wok_3': 9,
  'f_wok_4': 11,
  'f_wok_5': 22,
  'f_wok_6': 4,
  'f_tokyo_1': 24,
  'f_tokyo_2': 7,
  'f_tokyo_3': 38,
  'f_tokyo_4': 26,
  'f_tokyo_5': 22,
  'f_tokyo_6': 6,
  'f_sugar_1': 8,
  'f_sugar_2': 5,
  'f_sugar_3': 8,
  'f_sugar_4': 7,
  'f_sugar_5': 4,
  'f_sugar_6': 6,
  'f_green_1': 36,
  'f_green_2': 18,
  'f_green_3': 38,
  'f_green_4': 15,
  'f_green_5': 2,
  'f_green_6': 14,
  'f_dosa_1': 9,
  'f_dosa_2': 9,
  'f_dosa_3': 12,
  'f_dosa_4': 16,
  'f_dosa_5': 5,
  'f_dosa_6': 3,
};

List<FoodItem> seedFoods() => [
      // Spice Route
      _f('r_spice', 1, 'Chicken Dum Biryani', 'Long-grain basmati layered with tender chicken, saffron and fried onions, sealed and slow-cooked on dum. Served with raita and salan.', 289, 'biryani', '🍛', veg: false, popular: true, rating: 4.7, count: 1840, cal: 780),
      _f('r_spice', 2, 'Paneer Tikka Biryani', 'Smoky tandoori paneer tossed into fragrant biryani rice with mint and caramelised onions.', 259, 'biryani', '🍚', rating: 4.4, count: 640, cal: 690),
      _f('r_spice', 3, 'Butter Chicken', 'Charred chicken tikka simmered in a velvety tomato, butter and cream gravy with kasuri methi.', 319, 'north_indian', '🍗', veg: false, popular: true, rating: 4.8, count: 2210, cal: 620),
      _f('r_spice', 4, 'Dal Makhani', 'Black lentils slow-cooked overnight with butter and cream. Rich, smoky and comforting.', 199, 'north_indian', '🥘', rating: 4.5, count: 980, cal: 410),
      _f('r_spice', 5, 'Garlic Butter Naan', 'Soft tandoor-baked naan brushed with garlic butter and coriander.', 59, 'north_indian', '🫓', rating: 4.4, count: 1500, cal: 260),
      _f('r_spice', 6, 'Gulab Jamun (2 pcs)', 'Melt-in-the-mouth milk dumplings soaked in cardamom sugar syrup.', 89, 'dessert', '🍡', rating: 4.6, count: 720, cal: 300),

      // Burger Barn
      _f('r_burger', 1, 'Classic Smash Burger', 'Two smashed chicken patties, cheddar, pickles, onions and our house barn sauce on a toasted brioche bun.', 199, 'burger', '🍔', veg: false, popular: true, rating: 4.6, count: 2650, cal: 720),
      _f('r_burger', 2, 'Double Cheese Smash', 'Double patty, double cheese, caramelised onions and smoky mayo. For the truly hungry.', 279, 'burger', '🍔', veg: false, rating: 4.5, count: 1210, cal: 940),
      _f('r_burger', 3, 'Crispy Paneer Burger', 'Crunchy spiced paneer slab with lettuce, tomato and chipotle mayo.', 179, 'burger', '🍔', popular: true, rating: 4.4, count: 1430, cal: 610),
      _f('r_burger', 4, 'Peri Peri Fries', 'Crispy skin-on fries dusted with fiery peri peri seasoning.', 119, 'burger', '🍟', rating: 4.3, count: 1980, cal: 380),
      _f('r_burger', 5, 'Oreo Thick Shake', 'Vanilla ice cream blended thick with crushed Oreo cookies.', 149, 'drinks', '🥤', rating: 4.6, count: 860, cal: 520),
      _f('r_burger', 6, 'Chicken Wings (6 pcs)', 'Crispy wings tossed in sticky honey sriracha glaze.', 229, 'burger', '🍗', veg: false, rating: 4.4, count: 540, cal: 590),

      // Napoli Slice
      _f('r_pizza', 1, 'Margherita', 'San Marzano tomato, fresh mozzarella, basil and extra-virgin olive oil on a wood-fired crust.', 249, 'pizza', '🍕', popular: true, rating: 4.6, count: 1320, cal: 820),
      _f('r_pizza', 2, 'Farmhouse Veggie', 'Bell peppers, onion, mushrooms, olives and sweet corn with mozzarella.', 329, 'pizza', '🍕', rating: 4.4, count: 760, cal: 900),
      _f('r_pizza', 3, 'Pepperoni Classic', 'Generous chicken pepperoni with mozzarella and oregano.', 399, 'pizza', '🍕', veg: false, popular: true, rating: 4.7, count: 1110, cal: 980),
      _f('r_pizza', 4, 'Truffle Mushroom', 'Wild mushrooms, truffle oil, garlic cream and parmesan.', 429, 'pizza', '🍄', rating: 4.5, count: 420, cal: 870),
      _f('r_pizza', 5, 'Garlic Breadsticks', 'Freshly baked breadsticks with garlic butter and cheesy dip.', 129, 'pizza', '🥖', rating: 4.3, count: 690, cal: 340),
      _f('r_pizza', 6, 'Tiramisu', 'Classic espresso-soaked ladyfingers layered with mascarpone cream.', 179, 'dessert', '🍰', rating: 4.6, count: 380, cal: 420),

      // Wok Express
      _f('r_wok', 1, 'Veg Hakka Noodles', 'Wok-tossed noodles with crunchy vegetables, soy and spring onion.', 169, 'chinese', '🍜', popular: true, rating: 4.3, count: 1890, cal: 540),
      _f('r_wok', 2, 'Chilli Chicken', 'Crispy chicken tossed with green chillies, peppers and a hot soy glaze.', 239, 'chinese', '🌶️', veg: false, rating: 4.5, count: 1540, cal: 560),
      _f('r_wok', 3, 'Veg Manchurian Gravy', 'Vegetable dumplings in a tangy, garlicky Manchurian sauce.', 189, 'chinese', '🥡', rating: 4.2, count: 980, cal: 480),
      _f('r_wok', 4, 'Schezwan Fried Rice', 'Fiery schezwan-spiced fried rice tossed with crunchy vegetables.', 179, 'chinese', '🍚', rating: 4.2, count: 1200, cal: 610),
      _f('r_wok', 5, 'Chicken Momos (8 pcs)', 'Steamed dumplings stuffed with juicy chicken, served with red chutney.', 149, 'chinese', '🥟', veg: false, popular: true, rating: 4.6, count: 2300, cal: 390),
      _f('r_wok', 6, 'Honey Chilli Potato', 'Crispy potato fingers tossed in honey, chilli and sesame.', 159, 'chinese', '🥔', rating: 4.4, count: 870, cal: 450),

      // Tokyo Bento
      _f('r_tokyo', 1, 'Salmon Nigiri (6 pcs)', 'Hand-pressed sushi rice topped with fresh Atlantic salmon.', 449, 'sushi', '🍣', veg: false, popular: true, rating: 4.8, count: 410, cal: 360),
      _f('r_tokyo', 2, 'Avocado Maki', 'Creamy avocado and cucumber rolled in seasoned rice and nori.', 299, 'sushi', '🥑', rating: 4.4, count: 260, cal: 310),
      _f('r_tokyo', 3, 'Chicken Katsu Bento', 'Panko-crusted chicken cutlet, rice, pickles, salad and katsu sauce.', 389, 'sushi', '🍱', veg: false, rating: 4.6, count: 520, cal: 840),
      _f('r_tokyo', 4, 'Spicy Tuna Roll', 'Tuna, spicy mayo, cucumber and toasted sesame.', 429, 'sushi', '🍣', veg: false, rating: 4.5, count: 300, cal: 380),
      _f('r_tokyo', 5, 'Miso Ramen', 'Rich miso broth with noodles, tofu, corn, nori and scallions.', 349, 'sushi', '🍜', rating: 4.5, count: 340, cal: 650),
      _f('r_tokyo', 6, 'Matcha Iced Latte', 'Ceremonial-grade matcha whisked with chilled milk.', 189, 'drinks', '🍵', rating: 4.4, count: 210, cal: 180),

      // Sugar Rush
      _f('r_sugar', 1, 'Belgian Chocolate Waffle', 'Crisp golden waffle drizzled with warm Belgian chocolate.', 189, 'dessert', '🧇', popular: true, rating: 4.7, count: 1290, cal: 560),
      _f('r_sugar', 2, 'Red Velvet Pastry', 'Moist red velvet sponge with cream cheese frosting.', 129, 'dessert', '🍰', rating: 4.5, count: 760, cal: 390),
      _f('r_sugar', 3, 'Blueberry Cheesecake', 'Baked New York cheesecake with a tangy blueberry compote.', 219, 'dessert', '🫐', popular: true, rating: 4.8, count: 980, cal: 450),
      _f('r_sugar', 4, 'Sizzling Brownie', 'Hot fudge brownie served with vanilla ice cream and chocolate sauce.', 199, 'dessert', '🍫', rating: 4.7, count: 1120, cal: 610),
      _f('r_sugar', 5, 'Alphonso Mango Gelato', 'Silky gelato made with real Alphonso mango pulp.', 149, 'dessert', '🍨', rating: 4.6, count: 540, cal: 240),
      _f('r_sugar', 6, 'Iced Cold Coffee', 'Strong brewed coffee shaken with milk and ice.', 129, 'drinks', '🧋', rating: 4.4, count: 830, cal: 210),

      // Green Bowl
      _f('r_green', 1, 'Grilled Chicken Salad', 'Herb-grilled chicken, mixed greens, cherry tomatoes, cucumber and lemon vinaigrette.', 279, 'healthy', '🥗', veg: false, popular: true, rating: 4.5, count: 620, cal: 380),
      _f('r_green', 2, 'Quinoa Buddha Bowl', 'Quinoa, roasted chickpeas, hummus, avocado and tahini dressing.', 299, 'healthy', '🥗', popular: true, rating: 4.6, count: 540, cal: 520),
      _f('r_green', 3, 'Grilled Salmon Plate', 'Pan-seared salmon with sautéed greens, herbed potatoes and a lemon butter sauce.', 449, 'healthy', '🐟', veg: false, rating: 4.7, count: 310, cal: 560),
      _f('r_green', 4, 'Falafel Wrap', 'Crispy falafel, pickled veggies and garlic tahini in a whole-wheat wrap.', 219, 'rolls', '🌯', rating: 4.4, count: 470, cal: 480),
      _f('r_green', 5, 'Cold-pressed Green Juice', 'Spinach, cucumber, apple, celery and ginger. No added sugar.', 149, 'drinks', '🧃', rating: 4.3, count: 260, cal: 120),
      _f('r_green', 6, 'Greek Yogurt Parfait', 'Thick yogurt layered with granola, honey and fresh berries.', 169, 'dessert', '🥣', rating: 4.5, count: 230, cal: 290),

      // Dosa Corner
      _f('r_dosa', 1, 'Masala Dosa', 'Paper-thin crispy dosa with spiced potato filling, sambar and two chutneys.', 119, 'south_indian', '🥞', popular: true, rating: 4.7, count: 3420, cal: 420),
      _f('r_dosa', 2, 'Ghee Roast Dosa', 'Golden dosa roasted with pure ghee for extra crunch and aroma.', 149, 'south_indian', '🥞', rating: 4.6, count: 1650, cal: 470),
      _f('r_dosa', 3, 'Idli Vada Combo', 'Two soft idlis and a crispy medu vada with sambar and coconut chutney.', 99, 'south_indian', '🥥', popular: true, rating: 4.5, count: 2100, cal: 380),
      _f('r_dosa', 4, 'Mini Tiffin', 'Mini idli, mini dosa, kesari bath and pongal — a little of everything.', 179, 'south_indian', '🍱', rating: 4.6, count: 980, cal: 610),
      _f('r_dosa', 5, 'Rava Kesari', 'Warm semolina pudding with ghee, cashews and saffron.', 79, 'dessert', '🍮', rating: 4.4, count: 640, cal: 330),
      _f('r_dosa', 6, 'Filter Coffee', 'Strong decoction coffee with frothy hot milk, served the traditional way.', 49, 'drinks', '☕', rating: 4.8, count: 2890, cal: 90),
    ];

/// A few weeks of past orders for the demo customer, so "Your usual",
/// QuickBite AI's memory and the nutrition tracker have something to show.
/// Dosa breakfasts, biryani dinners and a salad lunch, at realistic times.
List<FoodOrder> seedHistory({DateTime? now}) {
  final today = now ?? DateTime.now();
  final foods = {for (final f in seedFoods()) f.id: f};
  final restaurants = {for (final r in seedRestaurants()) r.id: r};
  final customer = seedUsers().first;
  final home = customer.addresses.first;
  FoodOrder order(String id, int daysAgo, int hour, int minute, String rid, Map<String, int> items, {int? rating}) {
    final r = restaurants[rid]!;
    final day = today.subtract(Duration(days: daysAgo));
    final at = DateTime(day.year, day.month, day.day, hour, minute);
    final lines = [
      for (final e in items.entries)
        OrderLine(
          foodId: e.key,
          name: foods[e.key]!.name,
          emoji: foods[e.key]!.emoji,
          color: foods[e.key]!.color,
          price: foods[e.key]!.price,
          qty: e.value,
          isVeg: foods[e.key]!.isVeg,
          calories: foods[e.key]!.calories,
          protein: foods[e.key]!.protein,
        ),
    ];
    final subtotal = lines.fold<double>(0, (s, l) => s + l.total);
    final taxes = (subtotal * 0.05 * 100).round() / 100;
    final ms = at.millisecondsSinceEpoch;
    const min = 60000;
    return FoodOrder(
      id: id,
      customerId: customer.id,
      customerName: customer.name,
      customerPhone: customer.phone,
      restaurantId: r.id,
      restaurantName: r.name,
      restaurantEmoji: r.emoji,
      restaurantColor: r.color,
      restaurantAddress: r.address,
      restaurantLat: r.latitude,
      restaurantLng: r.longitude,
      restaurantOwnerId: r.ownerId,
      riderId: 'u_rider',
      riderName: 'Ravi Kumar',
      riderPhone: '+91 99001 22334',
      lines: lines,
      subtotal: subtotal,
      deliveryFee: r.deliveryFee,
      platformFee: 5,
      taxes: taxes,
      discount: 0,
      total: subtotal + r.deliveryFee + 5 + taxes,
      address: home,
      payment: PaymentMethod.upi,
      status: OrderStatus.delivered,
      createdAtMs: ms,
      statusTimes: {
        OrderStatus.placed.name: ms,
        OrderStatus.accepted.name: ms + 2 * min,
        OrderStatus.preparing.name: ms + 3 * min,
        OrderStatus.ready.name: ms + 15 * min,
        OrderStatus.pickedUp.name: ms + 18 * min,
        OrderStatus.delivered.name: ms + 31 * min,
      },
      riderProgress: 1,
      rating: rating,
      handover: 'otp',
      memberIds: [customer.id],
      distanceKm: 3.2,
    );
  }

  const dosa = {'f_dosa_1': 1, 'f_dosa_6': 1};
  const biryani = {'f_spice_1': 1, 'f_spice_6': 1};
  return [
    order('QBH00001', 0, 8, 20, 'r_dosa', dosa, rating: 5),
    order('QBH00002', 2, 20, 40, 'r_spice', biryani, rating: 5),
    order('QBH00003', 3, 8, 45, 'r_dosa', dosa),
    order('QBH00004', 4, 13, 10, 'r_green', {'f_green_2': 1, 'f_green_5': 1}, rating: 4),
    order('QBH00005', 6, 9, 5, 'r_dosa', dosa, rating: 5),
    order('QBH00006', 9, 21, 0, 'r_spice', biryani),
    order('QBH00007', 12, 8, 30, 'r_dosa', {'f_dosa_3': 1, 'f_dosa_6': 1}),
  ].where((o) => o.createdAt.isBefore(today)).toList();
}

/// Sample end-of-day surplus deals. Their pickup window is always "from now
/// for the next few hours", so the demo has live deals at any time of day.
List<SurplusDeal> seedDeals() {
  final now = DateTime.now().millisecondsSinceEpoch;
  const hour = 3600000;
  final restaurants = {for (final r in seedRestaurants()) r.id: r};
  SurplusDeal deal(String id, String rid, String title, String desc, double was, double price, int qty, int hours,
      {bool veg = true}) {
    final r = restaurants[rid]!;
    return SurplusDeal(
      id: id,
      restaurantId: rid,
      restaurantName: r.name,
      restaurantEmoji: r.emoji,
      color: r.color,
      title: title,
      description: desc,
      originalPrice: was,
      price: price,
      qtyLeft: qty,
      pickupFromMs: now,
      pickupUntilMs: now + hours * hour,
      isVeg: veg,
      latitude: r.latitude,
      longitude: r.longitude,
      address: r.address,
      createdAtMs: now,
    );
  }

  return [
    deal('d_sugar', 'r_sugar', 'Bakery surprise bag', "Today's pastries, brownies and a slice of cheesecake.", 450, 149, 5, 3),
    deal('d_spice', 'r_spice', 'Biryani rescue box', 'A full portion of the day\'s biryani with raita. Chicken or veg, chef\'s pick.', 320, 119, 4, 2, veg: false),
    deal('d_green', 'r_green', 'Salad & juice combo', 'Fresh bowls and cold-pressed juice made today.', 420, 159, 3, 4),
    deal('d_dosa', 'r_dosa', 'Tiffin leftovers', 'Idli, vada and chutneys from the evening batch.', 220, 69, 6, 3),
  ];
}
