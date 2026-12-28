// What a client knows before it has fetched anything, and what a brand new
// identity declares about the world.

// The genesis account starts as everybody's friend, and so does this server's
// host account when it has one -- two default friends, or one.
//
// It has to, or nothing works: an unrated account sits at exactly zero and is
// invisible to everyone, so a network where nobody has vouched for anybody has
// nothing anyone can see. Trusting the genesis gives a new arrival one anchor
// to see the world through, and gives the genesis a way to vouch for people
// who would otherwise be invisible forever.
//
// Two things about how it is done matter more than the fact of it.
//
// It is an ORDINARY RATING in the user's own config, not a rule in the client
// and not a rule on the server. It shows up in the friend list beside everyone
// else, and it can be removed like anyone else. A trust that cannot be seen or
// withdrawn is not a default, it is a policy wearing a default's clothes --
// and this whole project exists to avoid a reputation nobody chose.
//
// And it is seeded ONCE, when the identity is created. Re-adding it whenever
// it is missing would mean removing it never took, which is the same thing as
// not being able to remove it.
//
// Keyed by account ID, like every rating: the record hash of the account's
// first identity declaration, which for these two is the committed record's.
export function initialRatings({ genesisAccount, hostAccount, ownAccount }) {
  const ratings = {};

  // Neither account vouches for itself. Nobody contributes to their own
  // reputation anywhere else either.
  for (const account of [genesisAccount, hostAccount]) {
    if (!account || account === ownAccount) continue;
    ratings[account] = { friend: true, reported: false, net_votes: 0, cleared: false };
  }
  return ratings;
}

// A default friend's handle, bio and icon, read out of the committed
// declaration the client already holds at boot -- the genesis account's or the
// host account's.
//
// Every other name comes from a fetched identity declaration, and these two
// are committed files rather than published records. Without this the
// accounts everybody trusts by default are the ones nobody can see the name
// of, which is how the genesis once rendered as "someone" in the friend list.
//
// Returns the same shape a fetched identity declaration yields, so nothing
// downstream has to know where a profile came from.
export function declarationProfile(record) {
  if (!record?.payload) return null;

  let declaration;
  try {
    declaration = JSON.parse(record.payload);
  } catch {
    return null;
  }
  return profileOf(declaration);
}

// The profile an identity declaration gives: its title is the handle, its body
// the bio, and the first of its files the avatar (rules, section 3). The
// handle is optional, so it may be null while the rest is still there to show.
export function profileOf(declaration) {
  if (!declaration) return null;

  return {
    handle: declaration.title || null,
    bio: declaration.body || "",
    icon: declaration.file?.[0] || null,
  };
}
