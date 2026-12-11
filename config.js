// À remplir avec Supabase : Project Settings > API (Project URL et clé "anon public").
// Cette clé est faite pour être publique : ce sont les règles de supabase.sql qui protègent les données.
const CONFIG = {
  supabaseUrl: 'https://fsocbesnbvjknkciepfc.supabase.co',
  supabaseKey: 'sb_publishable_PTR-x8AHfLPJhOVOiewenA_p2WQabDM',
  machines: 4,        // de chaque sorte (lave-linge et sèche-linge), doit correspondre à "between 1 and 4" dans supabase.sql
  maxPerWeek: 2,      // par sorte de machine, doit correspondre au "< 2" dans supabase.sql
};
