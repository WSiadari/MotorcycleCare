// Defaults the app offers when a service is recorded or a rule is added. Not test data: the screens use
// them with every backend.

/// Default work description for each component (pre-filled in Record Maintenance).
const defaultWorkDescription = {
  'gear': 'Replaced gear oil (120 ml)',
  'engine': 'Replaced engine oil (0.8 L)',
  'air': 'Replaced air filter element',
  'spark': 'Replaced spark plug (NGK)',
  'brake': 'Replaced front brake pads',
  'cvt': 'Replaced CVT belt',
  'chain': 'Cleaned and lubricated drive chain',
  'coolant': 'Replaced coolant',
};

/// Components the admin can add as a rule, with recommended intervals.
const componentPresets = <(String key, String name, int km, int months)>[
  ('engine', 'Engine Oil', 2000, 3),
  ('gear', 'Gear Oil', 4000, 6),
  ('air', 'Air Filter', 8000, 12),
  ('spark', 'Spark Plug', 8000, 12),
  ('brake', 'Brake Pads', 12000, 12),
  ('shoes', 'Brake Shoes', 10000, 12),
  ('cvt', 'CVT Belt', 24000, 24),
  ('chain', 'Drive Chain', 4000, 6),
  ('coolant', 'Coolant', 20000, 24),
  ('battery', 'Battery', 20000, 24),
  ('tire', 'Tire Check', 5000, 6),
];
