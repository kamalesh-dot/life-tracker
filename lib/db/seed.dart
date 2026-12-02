import 'package:drift/drift.dart';

import '../util/dates.dart';
import 'database.dart';

/// (text, author, category)
const builtInQuotes = <(String, String, String)>[
  // discipline
  ('We are what we repeatedly do. Excellence, then, is not an act, but a habit.', 'Will Durant', 'discipline'),
  ('Discipline is choosing between what you want now and what you want most.', 'Abraham Lincoln (attributed)', 'discipline'),
  ('Motivation gets you going, but discipline keeps you growing.', 'John C. Maxwell', 'discipline'),
  ('Small disciplines repeated with consistency every day lead to great achievements gained slowly over time.', 'John C. Maxwell', 'discipline'),
  ('The secret of your future is hidden in your daily routine.', 'Mike Murdock', 'discipline'),
  ('Don\'t watch the clock; do what it does. Keep going.', 'Sam Levenson', 'discipline'),
  ('Success is the sum of small efforts, repeated day in and day out.', 'Robert Collier', 'discipline'),
  ('You will never always be motivated, so you must learn to be disciplined.', 'Unknown', 'discipline'),
  ('Do something today that your future self will thank you for.', 'Sean Patrick Flanery', 'discipline'),
  ('It\'s not about having time. It\'s about making time.', 'Unknown', 'discipline'),
  ('The pain of discipline is far less than the pain of regret.', 'Sarah Bombell', 'discipline'),
  ('First we make our habits, then our habits make us.', 'Charles C. Noble', 'discipline'),
  ('Action is the foundational key to all success.', 'Pablo Picasso', 'discipline'),
  ('Well done is better than well said.', 'Benjamin Franklin', 'discipline'),
  ('Lost time is never found again.', 'Benjamin Franklin', 'discipline'),
  ('You do not rise to the level of your goals. You fall to the level of your systems.', 'James Clear', 'discipline'),
  ('Every action you take is a vote for the type of person you wish to become.', 'James Clear', 'discipline'),
  ('Never miss twice.', 'James Clear', 'discipline'),
  ('A river cuts through rock not because of its power, but because of its persistence.', 'Jim Watkins', 'discipline'),
  ('Starve your distractions, feed your focus.', 'Unknown', 'discipline'),
  ('No bad days. Only days you showed up and days you learned.', 'Life Tracker', 'discipline'),
  // study
  ('An investment in knowledge pays the best interest.', 'Benjamin Franklin', 'study'),
  ('Live as if you were to die tomorrow. Learn as if you were to live forever.', 'Mahatma Gandhi', 'study'),
  ('The expert in anything was once a beginner.', 'Helen Hayes', 'study'),
  ('Education is the most powerful weapon which you can use to change the world.', 'Nelson Mandela', 'study'),
  ('The beautiful thing about learning is that nobody can take it away from you.', 'B.B. King', 'study'),
  ('Learning never exhausts the mind.', 'Leonardo da Vinci', 'study'),
  ('Tell me and I forget. Teach me and I remember. Involve me and I learn.', 'Benjamin Franklin (attributed)', 'study'),
  ('Push yourself, because no one else is going to do it for you.', 'Unknown', 'study'),
  ('Study while others are sleeping; work while others are loafing.', 'William A. Ward', 'study'),
  ('There are no shortcuts to any place worth going.', 'Beverly Sills', 'study'),
  ('Code is like humor. When you have to explain it, it\'s bad.', 'Cory House', 'study'),
  ('First, solve the problem. Then, write the code.', 'John Johnson', 'study'),
  ('Practice makes progress, not perfect.', 'Unknown', 'study'),
  ('It always seems impossible until it\'s done.', 'Nelson Mandela', 'study'),
  ('Focus on being productive instead of busy.', 'Tim Ferriss', 'study'),
  ('The more that you read, the more things you will know.', 'Dr. Seuss', 'study'),
  ('Don\'t let what you cannot do interfere with what you can do.', 'John Wooden', 'study'),
  ('One hour of focused study beats five hours of distracted study.', 'Unknown', 'study'),
  ('Understanding is deeper than knowledge.', 'Unknown', 'study'),
  // fitness
  ('Take care of your body. It\'s the only place you have to live.', 'Jim Rohn', 'fitness'),
  ('The only bad workout is the one that didn\'t happen.', 'Unknown', 'fitness'),
  ('Strength does not come from physical capacity. It comes from an indomitable will.', 'Mahatma Gandhi', 'fitness'),
  ('Your body can stand almost anything. It\'s your mind that you have to convince.', 'Unknown', 'fitness'),
  ('A healthy outside starts from the inside.', 'Robert Urich', 'fitness'),
  ('Exercise is king. Nutrition is queen. Put them together and you\'ve got a kingdom.', 'Jack LaLanne', 'fitness'),
  ('It does not matter how slowly you go as long as you do not stop.', 'Confucius', 'fitness'),
  ('Sweat is just fat crying.', 'Unknown', 'fitness'),
  ('Wake up. Work out. Look hot. Kick ass.', 'Unknown', 'fitness'),
  ('Health is a relationship between you and your body.', 'Terri Guillemets', 'fitness'),
  ('To enjoy the glow of good health, you must exercise.', 'Gene Tunney', 'fitness'),
  ('Rest when you\'re weary. Refresh and renew yourself.', 'Ralph Marston', 'fitness'),
  ('Self-care is not selfish. You cannot serve from an empty vessel.', 'Eleanor Brown', 'fitness'),
  ('Drink water, sleep early, move daily.', 'Unknown', 'fitness'),
  ('Strive for progress, not perfection.', 'Unknown', 'fitness'),
  ('Motivation is what gets you started. Habit is what keeps you going.', 'Jim Ryun', 'fitness'),
  ('If it doesn\'t challenge you, it doesn\'t change you.', 'Fred DeVito', 'fitness'),
  ('Fall in love with taking care of yourself.', 'Unknown', 'fitness'),
  // finance
  ('Do not save what is left after spending, but spend what is left after saving.', 'Warren Buffett', 'finance'),
  ('Beware of little expenses. A small leak will sink a great ship.', 'Benjamin Franklin', 'finance'),
  ('A budget is telling your money where to go instead of wondering where it went.', 'Dave Ramsey', 'finance'),
  ('The habit of saving is itself an education.', 'T.T. Munger', 'finance'),
  ('Wealth consists not in having great possessions, but in having few wants.', 'Epictetus', 'finance'),
  ('It\'s not how much money you make, but how much money you keep.', 'Robert Kiyosaki', 'finance'),
  ('Too many people spend money they haven\'t earned to buy things they don\'t want to impress people they don\'t like.', 'Will Rogers', 'finance'),
  ('Financial freedom is available to those who learn about it and work for it.', 'Robert Kiyosaki', 'finance'),
  ('Money is a terrible master but an excellent servant.', 'P.T. Barnum', 'finance'),
  ('The stock market is a device for transferring money from the impatient to the patient.', 'Warren Buffett', 'finance'),
  ('Compound interest is the eighth wonder of the world.', 'Albert Einstein (attributed)', 'finance'),
  ('Never spend your money before you have it.', 'Thomas Jefferson', 'finance'),
  ('Price is what you pay. Value is what you get.', 'Warren Buffett', 'finance'),
  ('Rich people stay rich by living like they\'re broke.', 'Unknown', 'finance'),
  ('Track every rupee and the rupees will start working for you.', 'Life Tracker', 'finance'),
  ('Small savings today, big freedom tomorrow.', 'Unknown', 'finance'),
  ('Buy less, choose well.', 'Vivienne Westwood', 'finance'),
  // mindset
  ('Whether you think you can or you think you can\'t, you\'re right.', 'Henry Ford', 'mindset'),
  ('The best time to plant a tree was 20 years ago. The second best time is now.', 'Chinese proverb', 'mindset'),
  ('Believe you can and you\'re halfway there.', 'Theodore Roosevelt', 'mindset'),
  ('What you get by achieving your goals is not as important as what you become.', 'Zig Ziglar', 'mindset'),
  ('Fall seven times, stand up eight.', 'Japanese proverb', 'mindset'),
  ('The only way to do great work is to love what you do.', 'Steve Jobs', 'mindset'),
  ('Act as if what you do makes a difference. It does.', 'William James', 'mindset'),
  ('You are never too old to set another goal or to dream a new dream.', 'C.S. Lewis (attributed)', 'mindset'),
  ('Difficult roads often lead to beautiful destinations.', 'Unknown', 'mindset'),
  ('Happiness is not something ready made. It comes from your own actions.', 'Dalai Lama', 'mindset'),
  ('Be stronger than your excuses.', 'Unknown', 'mindset'),
  ('The mind is everything. What you think you become.', 'Buddha (attributed)', 'mindset'),
  ('Start where you are. Use what you have. Do what you can.', 'Arthur Ashe', 'mindset'),
  ('A year from now you may wish you had started today.', 'Karen Lamb', 'mindset'),
  ('Doubt kills more dreams than failure ever will.', 'Suzy Kassem', 'mindset'),
  ('Stay patient and trust your journey.', 'Unknown', 'mindset'),
  ('Yesterday you said tomorrow. Just do it.', 'Nike', 'mindset'),
  ('Great things never come from comfort zones.', 'Unknown', 'mindset'),
  ('Dream big. Start small. Act now.', 'Robin Sharma', 'mindset'),
  ('You don\'t have to be great to start, but you have to start to be great.', 'Zig Ziglar', 'mindset'),
  ('Every day may not be good, but there\'s something good in every day.', 'Alice Morse Earle', 'mindset'),
  ('Your only limit is you.', 'Unknown', 'mindset'),
  ('A bad day is not a bad life. Reset and go again tomorrow.', 'Life Tracker', 'mindset'),
  ('New record. Remember this feeling and protect it tomorrow.', 'Life Tracker', 'mindset'),
];

const defaultMonthGoals = ['Read 2 Books', 'Garden Clean'];

Future<void> seedDatabase(AppDatabase db) async {
  final today = todayKey();
  await db.batch((b) {
    b.insertAll(db.quotes, [
      for (final q in builtInQuotes)
        QuotesCompanion.insert(body: q.$1, author: Value(q.$2), category: Value(q.$3)),
    ]);

    b.insertAll(db.categories, [
      for (final c in const [
        ('Food', '🍔', 0xFFFF8A3D),
        ('Groceries', '🛒', 0xFF8BC34A),
        ('Transport', '⛽', 0xFF42A5F5),
        ('Bike', '🏍️', 0xFF26A69A),
        ('Home & Rent', '🏠', 0xFFAB47BC),
        ('Bills', '💡', 0xFFFFCA28),
        ('Shopping', '🛍️', 0xFFEC407A),
        ('Health', '💊', 0xFFEF5350),
        ('Education', '📚', 0xFF5C6BC0),
        ('Entertainment', '🎬', 0xFF7E57C2),
        ('Subscriptions', '📺', 0xFF78909C),
        ('Gifts', '🎁', 0xFFFF7043),
        ('Other', '📦', 0xFF9E9E9E),
      ])
        CategoriesCompanion.insert(name: c.$1, icon: Value(c.$2), color: Value(c.$3)),
      for (final c in const [
        ('Salary', '💼', 0xFF4CAF7A),
        ('Freelance', '💻', 0xFF26C6DA),
        ('Gift received', '🎁', 0xFFFFB74D),
        ('Other income', '💰', 0xFF9CCC65),
      ])
        CategoriesCompanion.insert(name: c.$1, icon: Value(c.$2), color: Value(c.$3), income: const Value(true)),
    ]);

    b.insertAll(db.habits, [
      HabitsCompanion.insert(name: 'Read', icon: const Value('📖'), unit: const Value('min'), target: const Value(20), startDay: Value(today)),
      HabitsCompanion.insert(name: 'Workout', icon: const Value('🏋️'), schedule: const Value('days'), days: const Value('1,3,5'), startDay: Value(today)),
      HabitsCompanion.insert(name: 'Drink water', icon: const Value('💧'), unit: const Value('times'), target: const Value(8), startDay: Value(today)),
      // Selfcare
      HabitsCompanion.insert(name: 'Skincare AM', icon: const Value('🧴'), kind: const Value('selfcare'), startDay: Value(today)),
      HabitsCompanion.insert(name: 'Skincare PM', icon: const Value('🌙'), kind: const Value('selfcare'), startDay: Value(today)),
      HabitsCompanion.insert(name: 'Grooming', icon: const Value('✂️'), kind: const Value('selfcare'), schedule: const Value('weekly'), weeklyTarget: const Value(1), startDay: Value(today)),
      // Sunday routine (only due on Sundays)
      for (final s in const [
        ('Plan the week', '🗓️'),
        ('Clean room', '🧹'),
        ('Laundry', '🧺'),
        ('Review finances', '💰'),
        ('Meal prep', '🥗'),
      ])
        HabitsCompanion.insert(
            name: s.$1, icon: Value(s.$2), kind: const Value('sunday'), schedule: const Value('days'), days: const Value('7'), startDay: Value(today)),
    ]);

    b.insertAll(db.subjects, [
      SubjectsCompanion.insert(name: 'Java', color: const Value(0xFFFF8A3D)),
      SubjectsCompanion.insert(name: 'Aptitude', color: const Value(0xFF42A5F5)),
    ]);

    b.insertAll(db.maintenanceItems, [
      MaintenanceItemsCompanion.insert(asset: 'bike', name: 'Engine oil change', icon: const Value('🛢️'), intervalKm: const Value(3000)),
      MaintenanceItemsCompanion.insert(asset: 'bike', name: 'Chain lube', icon: const Value('⛓️'), intervalKm: const Value(500)),
      MaintenanceItemsCompanion.insert(asset: 'bike', name: 'Tyre pressure check', icon: const Value('🛞'), intervalDays: const Value(14), remindDays: const Value(1)),
      MaintenanceItemsCompanion.insert(asset: 'bike', name: 'Air filter', icon: const Value('🌬️'), intervalKm: const Value(6000)),
      MaintenanceItemsCompanion.insert(asset: 'bike', name: 'General service', icon: const Value('🔧'), intervalKm: const Value(3000), intervalDays: const Value(120)),
      MaintenanceItemsCompanion.insert(asset: 'bike', name: 'Insurance', icon: const Value('🛡️'), intervalDays: const Value(365), remindDays: const Value(15)),
      MaintenanceItemsCompanion.insert(asset: 'bike', name: 'PUC certificate', icon: const Value('📄'), intervalDays: const Value(180), remindDays: const Value(7)),
      MaintenanceItemsCompanion.insert(asset: 'home', name: 'Water filter', icon: const Value('💧'), intervalDays: const Value(90)),
      MaintenanceItemsCompanion.insert(asset: 'home', name: 'AC service', icon: const Value('❄️'), intervalDays: const Value(180)),
      MaintenanceItemsCompanion.insert(asset: 'home', name: 'Gas cylinder', icon: const Value('🔥'), intervalDays: const Value(45), remindDays: const Value(5)),
      MaintenanceItemsCompanion.insert(asset: 'home', name: 'Pest control', icon: const Value('🐜'), intervalDays: const Value(90)),
    ]);
  });

  final subs = await db.select(db.subjects).get();
  await db.batch((b) {
    for (final s in subs) {
      final topics = s.name == 'Java'
          ? ['OOP basics', 'Collections', 'Exceptions', 'Streams & Lambdas', 'Multithreading', 'JDBC']
          : ['Percentages', 'Profit & Loss', 'Time & Work', 'Time, Speed & Distance', 'Probability', 'Logical reasoning'];
      b.insertAll(db.topics, [
        for (var i = 0; i < topics.length; i++)
          TopicsCompanion.insert(subjectId: s.id, name: topics[i], sortOrder: Value(i)),
      ]);
    }
  });
}
