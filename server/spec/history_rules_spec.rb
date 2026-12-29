# frozen_string_literal: true

require_relative "spec_helper"
require "agnostic/accounts"

# The rules that turn on a record's history (sections 3 and 5 to 8).
class HistoryRulesSpec < Minitest::Test
  include ChainHelpers

  def setup
    setup_chain
    @bob = declare("bob").digest
    @carol = declare("carol", ack: [@bob]).digest
  end

  def notice(name, account, kind, ack:, field: "pubkey", **extra)
    sign(name, { "ack" => ack.sort, "id" => account, "type" => "reputablechat:notice:#{version}", "kind" => kind }
                 .merge(extra.transform_keys(&:to_s)), field: field)
  end

  # --- history and accounts -----------------------------------------------------

  def test_a_record_waits_for_what_it_acknowledges_then_joins
    first = post("bob", @bob, ack: [@carol], scores: rating("first"))
    second = post("bob", @bob, ack: [first.digest], scores: rating("second"))

    assert_equal :pending, @ingest.submit(second).status
    accept(first)
    assert @store.known?(second.digest), "the held record was not accepted once its parent arrived"
  end

  def test_id_names_a_first_declaration_in_the_records_history
    dave = declare("dave").digest
    refuse(post("dave", dave, ack: [@bob]), /id names no first identity declaration/)
  end

  def test_a_record_signed_by_a_key_the_account_never_had_is_refused
    refuse(post("mallory", @bob, ack: [@carol]), /neither the account's last confirmed key/)
  end

  def test_a_record_acks_only_records_of_its_own_version
    load_examples
    release = Examples.records.find { |r| r["type"] == "reputablechat:release:v0.002" }
    refuse(post("bob", @bob, ack: [release.digest]), /acks a record of v0.002/)
  end

  def test_endorse_names_only_records_in_the_history
    later = accept(post("carol", @carol, ack: [@carol], scores: rating("later")))
    refuse(post("bob", @bob, ack: [@bob], endorse: [later.digest]), /endorse names a record outside/)
  end

  # --- keys -------------------------------------------------------------------------

  def test_a_superseded_key_still_signs_and_contests_the_change
    change = accept(notice("bob", @bob, "key-change", ack: [@carol], body: pub("bob-new")))
    accept(post("bob-new", @bob, ack: [change.digest], scores: rating("new key")))
    contest = accept(post("bob", @bob, ack: [change.digest], scores: rating("that was not me")))

    assert @store.fetch(contest.digest).facts["contests"]
    later = post("carol", @carol, ack: [contest.digest])
    view = Agnostic::View.of(later, store: @store, histories: Agnostic::Histories.new(@store), genesis: tim)
    assert view.disputed?(@bob), "a contest disputes the account"
  end

  def test_a_master_key_change_is_signed_with_the_current_master_key
    erin = declare("erin", mpubkey: pub("erin-master")).digest
    refuse(notice("erin", erin, "master-key-change", ack: [erin], body: pub("erin-master-2")),
           /signed with the current master key/)
    accept(notice("erin-master", erin, "master-key-change", ack: [erin], body: pub("erin-master-2"),
                                                            field: "mpubkey"))
  end

  def test_an_account_without_a_master_key_cannot_change_one
    refuse(notice("bob", @bob, "master-key-change", ack: [@carol], body: pub("bob-master")),
           /signed with the current master key/)
  end

  # --- quorums and adjudicators ---------------------------------------------------------

  def test_a_quorum_needs_more_than_half_of_the_adjudicators
    change = accept(notice("carol", @carol, "key-change", ack: [@carol], body: pub("carol-new")))
    refuse(notice("carol-new", @carol, "quorum", ack: [change.digest], target: [change.digest]), /more than half/)

    endorsement = accept(post("tim", tim, ack: [change.digest], scores: rating("Confirmed with Carol."), endorse: [change.digest]))
    quorum = accept(notice("carol-new", @carol, "quorum", ack: [endorsement.digest], target: [change.digest],
                                                       endorse: [endorsement.digest]))

    refuse(post("carol", @carol, ack: [quorum.digest]), /neither the account's last confirmed key/)
    accept(post("carol-new", @carol, ack: [quorum.digest]))
  end

  def test_a_quorum_voids_the_changes_tentative_when_it_was_signed
    mine = accept(notice("carol", @carol, "key-change", ack: [@carol], body: pub("carol-new")))
    theirs = accept(notice("carol", @carol, "key-change", ack: [@carol], body: pub("carol-thief"), ts: @now + 1))
    endorsement = accept(post("tim", tim, ack: [mine.digest, theirs.digest], endorse: [mine.digest]))
    quorum = accept(notice("carol-new", @carol, "quorum", ack: [endorsement.digest], target: [mine.digest],
                                                       endorse: [endorsement.digest]))

    refuse(post("carol-thief", @carol, ack: [quorum.digest]), /neither the account's last confirmed key/)
    refuse(notice("tim", tim, "quorum", ack: [quorum.digest], target: [theirs.digest]), /already void/)
  end

  # A quorum confirms the record it names and the records it relies on, and
  # voids what conflicts with them: A -> B -> C -> D in one line, each signed
  # with the key the one before introduced, then A -> F and D -> G
  # concurrent with each other.
  def test_a_quorum_confirms_the_line_it_names_and_voids_only_the_rival
    ab = accept(notice("carol", @carol, "key-change", ack: [@carol], body: pub("carol-b")))
    bc = accept(notice("carol-b", @carol, "key-change", ack: [ab.digest], body: pub("carol-c")))
    cd = accept(notice("carol-c", @carol, "key-change", ack: [bc.digest], body: pub("carol-d")))
    af = accept(notice("carol", @carol, "key-change", ack: [@carol], body: pub("carol-f"), ts: @now + 1))
    dg = accept(notice("carol-d", @carol, "key-change", ack: [cd.digest], body: pub("carol-g")))
    endorsement = accept(post("tim", tim, ack: [af.digest, dg.digest], endorse: [dg.digest]))
    quorum = accept(notice("carol-g", @carol, "quorum", ack: [endorsement.digest], target: [dg.digest],
                                                     endorse: [endorsement.digest]))

    accept(post("carol-g", @carol, ack: [quorum.digest]))
    %w[carol-c carol-f].each do |obsolete_or_void|
      refuse(post(obsolete_or_void, @carol, ack: [quorum.digest]), /neither the account's last confirmed key/)
    end
    refuse(notice("tim", tim, "quorum", ack: [quorum.digest], target: [af.digest]), /already void/)
  end

  def state(record) = Agnostic::Accounts.new(store: @store, genesis: @genesis).state(record.digest)

  # Tim, the adjudicator, endorses; the account posts the quorum, signed
  # with a key the quorum leaves it.
  def endorse_and_settle(*named, signer:, ack: named)
    endorsement = accept(post("tim", tim, ack: ack.map(&:digest), endorse: named.map(&:digest).sort, ts: @now += 1))
    accept(notice(signer, @carol, "quorum", ack: [endorsement.digest], target: named.map(&:digest).sort,
                                           endorse: [endorsement.digest], ts: @now += 1))
  end

  # RULE (yours): acknowledging a record is not confirming it. A quorum
  # confirms what it names and what that relies on, and nothing else: the
  # owner's key change acknowledges the message the notice disowns, and the
  # message is void all the same.
  def test_a_quorum_confirms_what_it_names_and_what_that_relies_on_and_nothing_else
    stolen = accept(post("carol", @carol, ack: [@carol], scores: rating("send me your coins")))
    disowned = accept(notice("carol", @carol, "compromised", ack: [stolen.digest], target: [stolen.digest]))
    change = accept(notice("carol", @carol, "key-change", ack: [disowned.digest], body: pub("carol-new")))
    assert_equal "disputed", state(stolen)

    endorse_and_settle(disowned, change, signer: "carol-new")
    assert_equal "void", state(stolen), "acknowledged by the change, but the change does not rely on it"
    assert_equal "confirmed", state(disowned)
    assert_equal "confirmed", state(change)
  end

  # RULE (yours): a compromised notice conflicts with each record it names.
  # Confirm the notice and they are void; confirm them and the notice is.
  def test_confirming_what_a_notice_names_voids_the_notice
    mine = accept(post("carol", @carol, ack: [@carol], scores: rating("really mine")))
    false_alarm = accept(notice("tim", tim, "compromised", ack: [mine.digest], target: [mine.digest]))
    assert_equal "disputed", state(mine)
    assert_equal "disputed", state(false_alarm)

    endorse_and_settle(mine, signer: "carol")
    assert_equal "confirmed", state(mine)
    assert_equal "void", state(false_alarm)
  end

  # RULE (yours): the server polices what it enforces -- keys, spends -- by
  # itself; anything else is disputed only when a notice names it.
  def test_a_dispute_over_keys_leaves_the_accounts_other_records_alone
    note = accept(post("carol", @carol, ack: [@carol], scores: rating("an ordinary message")))
    accept(notice("carol", @carol, "key-change", ack: [note.digest], body: pub("carol-a")))
    accept(notice("carol", @carol, "key-change", ack: [note.digest], body: pub("carol-b"), ts: @now + 1))

    assert_equal "valid", state(note)
  end

  # RULE (yours): a record relying on a disputed record is disputed with it,
  # and void with it.
  def test_a_record_shares_the_fate_of_the_change_whose_key_signs_it
    mine = accept(notice("carol", @carol, "key-change", ack: [@carol], body: pub("carol-new")))
    theirs = accept(notice("carol", @carol, "key-change", ack: [@carol], body: pub("carol-thief"), ts: @now + 1))
    signed = accept(post("carol-thief", @carol, ack: [theirs.digest], scores: rating("with the stolen key")))
    assert_equal "disputed", state(signed)

    endorse_and_settle(mine, signer: "carol-new", ack: [mine, signed])
    assert_equal "void", state(theirs)
    assert_equal "void", state(signed)
  end

  # RULE (yours): a quorum may name several records, each endorsed by more
  # than half of the adjudicators, but never two that conflict.
  def test_a_quorum_names_several_records_but_no_two_that_conflict
    mine = accept(notice("carol", @carol, "key-change", ack: [@carol], body: pub("carol-new")))
    theirs = accept(notice("carol", @carol, "key-change", ack: [@carol], body: pub("carol-thief"), ts: @now + 1))
    both = accept(post("tim", tim, ack: [mine.digest, theirs.digest], endorse: [mine.digest, theirs.digest].sort))
    refuse(notice("tim", tim, "quorum", ack: [both.digest], target: [mine.digest, theirs.digest].sort,
                                        endorse: [both.digest]), /two records that conflict/)

    note = accept(post("carol", @carol, ack: [@carol], scores: rating("unendorsed"), ts: @now + 2))
    one = accept(post("tim", tim, ack: [mine.digest, note.digest], endorse: [mine.digest], ts: @now + 3))
    refuse(notice("tim", tim, "quorum", ack: [one.digest], target: [mine.digest, note.digest].sort,
                                        endorse: [one.digest]), /each record it names/)
  end

  # RULE (yours): the account posts its quorum, with a key the quorum leaves
  # it -- so a thief can post one only where the thief wins -- and an
  # adjudicator does not post it at all.
  def test_the_winner_posts_the_quorum
    mine = accept(notice("carol", @carol, "key-change", ack: [@carol], body: pub("carol-new")))
    theirs = accept(notice("carol", @carol, "key-change", ack: [@carol], body: pub("carol-thief"), ts: @now + 1))
    endorsement = accept(post("tim", tim, ack: [mine.digest, theirs.digest], endorse: [mine.digest]))
    quorum = ->(signer, account = @carol) do
      notice(signer, account, "quorum", ack: [endorsement.digest], target: [mine.digest], endorse: [endorsement.digest])
    end

    refuse(quorum.call("carol-thief"), /does not void or make obsolete/)
    refuse(quorum.call("tim", tim), /posted by its account/)
    accept(quorum.call("carol-new"))
  end

  # RULE (yours): a quorum must confirm something not already confirmed, so
  # one posted after another, repeating it, is refused.
  def test_a_quorum_repeating_an_earlier_one_is_refused
    mine = accept(notice("carol", @carol, "key-change", ack: [@carol], body: pub("carol-new")))
    first = endorse_and_settle(mine, signer: "carol-new")
    refuse(notice("carol-new", @carol, "quorum", ack: [first.digest], target: [mine.digest], endorse: first.endorse,
                                                 ts: @now += 1), /not already confirmed/)
  end

  # RULE (yours): a dispute reaches the records of other accounts that rely
  # on it. Bob pays Carol, then disowns the payment; Carol's spend of what he
  # paid her is disputed with it. She may post the quorum that settles it,
  # but only once six heartbeats of one author hold the endorsement, so Bob
  # can post first.
  def test_an_account_relying_on_a_dispute_may_settle_it_after_six_heartbeats
    arcade = issue_to_bob.digest
    paid = accept(spend(arcade, arcade, ack: [arcade]))
    onward = accept(post("carol", @carol, ack: [paid.digest], transfer: { "currency" => arcade, "in" => [paid.digest],
                                                                         "out" => [{ "to" => @carol, "value" => "1" }] }))
    disowned = accept(notice("bob", @bob, "compromised", ack: [onward.digest], target: [paid.digest]))
    assert_equal "disputed", state(onward), "it relies on Bob's disputed payment"

    endorsement = accept(post("tim", tim, ack: [disowned.digest], endorse: [paid.digest]))
    settle = ->(ack) do
      notice("carol", @carol, "quorum", ack: ack, target: [paid.digest], endorse: [endorsement.digest], ts: @now += 1)
    end
    refuse(settle.call([endorsement.digest]), /six heartbeats/)

    host = declare("host", ack: [endorsement.digest]).digest
    beats = []
    6.times do
      ack = beats.empty? ? [host] : [beats.last.digest]
      beats << accept(post("host", host, ack: ack, ts: @now += 480, type: "reputablechat:heartbeat:#{version}"))
    end
    accept(settle.call([beats.last.digest]))
    assert_equal "confirmed", state(paid)
    assert_equal "void", state(disowned)
    assert_equal "valid", state(onward)
  end

  # Once the owner has used the master key, a quorum names only what that key
  # reached -- and an adjudicator's notice against what it did not, since an
  # adjudicator has no key of the account's to sign with, whichever of their
  # own keys they used.
  def test_an_adjudicators_notice_is_confirmed_after_the_owner_uses_the_master_key
    judge = declare("judge", mpubkey: pub("judge-master")).digest
    %w[judge judge-master].each do |signer|
      field = signer == "judge" ? "pubkey" : "mpubkey"
      erin, stolen, change = moved_with_the_master_key("erin-#{signer}", judge)
      disowned = accept(notice(signer, judge, "compromised", ack: [stolen.digest], target: [stolen.digest], field: field))
      endorsement = accept(post("judge", judge, ack: [change.digest, disowned.digest], endorse: [disowned.digest]))
      accept(notice("erin-#{signer}-new", erin, "quorum", ack: [endorsement.digest], target: [disowned.digest],
                                                          endorse: [endorsement.digest]))
      assert_equal "void", state(stolen)
    end
  end

  # The master key still prevails: the exemption does not reach a notice
  # against what the master key signed.
  def test_an_adjudicators_notice_against_the_master_key_is_not_confirmed
    judge = declare("judge", mpubkey: pub("judge-master")).digest
    erin, _, change = moved_with_the_master_key("erin", judge)
    against = accept(notice("judge-master", judge, "compromised", ack: [change.digest], target: [change.digest], field: "mpubkey"))
    endorsement = accept(post("judge", judge, ack: [against.digest], endorse: [against.digest]))
    refuse(notice("erin", erin, "quorum", ack: [endorsement.digest], target: [against.digest],
                                          endorse: [endorsement.digest]), /master-signed key change in dispute/)
  end

  # An account whose working key was stolen: a record the thief signed, and
  # the change the owner made with the master key, which the thief contests.
  def moved_with_the_master_key(name, judge)
    account = declare(name, ack: [judge], mpubkey: pub("#{name}-master"), adjudicators: [judge]).digest
    stolen = accept(post(name, account, ack: [account], scores: rating("the thief's friend")))
    change = accept(notice("#{name}-master", account, "key-change", ack: [stolen.digest], body: pub("#{name}-new"),
                                                                   field: "mpubkey"))
    [account, stolen, accept(post(name, account, ack: [change.digest])) && change]
  end

  def test_compromised_is_signed_by_the_account_or_one_of_its_adjudicators
    refuse(notice("bob", @bob, "compromised", ack: [@carol], target: [@carol]), /the account or one of its adjudicators/)
    accept(notice("carol", @carol, "compromised", ack: [@carol], target: [@carol]))
    accept(notice("tim", tim, "compromised", ack: [@carol], target: [@carol], ts: @now + 1))
  end

  def test_a_new_adjudicator_list_takes_effect_once_the_list_in_force_endorses_it
    proposal = accept(sign("carol", { "ack" => [@carol], "id" => @carol, "title" => "Carol",
                                      "type" => "reputablechat:identity:#{version}", "adjudicators" => [@bob] }))
    refuse(notice("bob", @bob, "compromised", ack: [proposal.digest], target: [@carol]), /adjudicators/)

    endorsement = accept(post("tim", tim, ack: [proposal.digest], endorse: [proposal.digest]))
    accept(notice("bob", @bob, "compromised", ack: [endorsement.digest], target: [@carol]))
  end

  # --- currency -------------------------------------------------------------------------

  def issue_to_bob
    accept(sign("arcade", { "ack" => [@carol], "title" => "Arcade", "type" => "reputablechat:identity:#{version}",
                            "transfer" => { "out" => [{ "to" => @bob, "value" => "100" }] } }))
  end

  def spend(output, arcade, ack:, to: @carol, keep: "99", ts: @now)
    out = [{ "to" => @bob, "value" => keep }, { "to" => to, "value" => (100 - keep.to_i).to_s }].sort_by { |o| o["to"] }
    post("bob", @bob, ack: ack, ts: ts, transfer: { "currency" => arcade, "in" => [output], "out" => out })
  end

  def test_only_a_currency_may_issue
    refuse(post("bob", @bob, ack: [@carol], transfer: { "out" => [{ "to" => @bob, "value" => "5" }] }), /not a currency/)
  end

  def test_a_spend_pays_only_accounts_in_its_history
    arcade = issue_to_bob.digest
    dave = declare("dave").digest
    refuse(spend(arcade, arcade, ack: [arcade], to: dave), /not in this record's history/)
  end

  def test_an_output_spent_in_the_history_cannot_be_spent_again
    arcade = issue_to_bob.digest
    paid = accept(spend(arcade, arcade, ack: [arcade]))
    refuse(spend(arcade, arcade, ack: [paid.digest], ts: @now + 1), /already spent/)
  end

  # RULE (yours): a double spend is the issuer's to settle; a quorum cannot
  # confirm either spend until the issuer has chosen.
  def test_a_quorum_does_not_confirm_a_double_spend_the_issuer_has_not_settled
    arcade = issue_to_bob.digest
    one = accept(spend(arcade, arcade, ack: [arcade]))
    two = accept(spend(arcade, arcade, ack: [arcade], keep: "98", ts: @now + 1))
    endorsement = accept(post("tim", tim, ack: [one.digest, two.digest], endorse: [one.digest]))
    refuse(notice("bob", @bob, "quorum", ack: [endorsement.digest], target: [one.digest], endorse: [endorsement.digest]),
           /until the issuer chooses/)
  end

  def test_a_spend_of_another_currency_is_refused
    arcade = issue_to_bob.digest
    refuse(spend(arcade, tim, ack: [arcade]), /not a currency|another currency/)
  end

  def test_the_issuer_chooses_one_double_spend_and_nobody_endorses_both
    arcade = issue_to_bob.digest
    one = accept(spend(arcade, arcade, ack: [arcade]))
    two = accept(spend(arcade, arcade, ack: [arcade], keep: "98", ts: @now + 1))

    refuse(post("arcade", arcade, ack: [one.digest, two.digest], endorse: [one.digest, two.digest].sort), /both spends/)
    choice = accept(post("arcade", arcade, ack: [one.digest, two.digest], endorse: [one.digest]))
    refuse(post("tim", tim, ack: [choice.digest], endorse: [two.digest]), /issuer chose the other/)
  end

  # --- heartbeats -------------------------------------------------------------------------

  def beat(ack:, ts:) = post("bob", @bob, ack: ack, ts: ts, type: "reputablechat:heartbeat:#{version}")

  def test_a_heartbeat_directly_acks_its_authors_previous_one_at_least_480_seconds_later
    first = accept(beat(ack: [@carol], ts: @now))
    between = accept(post("carol", @carol, ack: [first.digest]))

    refuse(beat(ack: [between.digest], ts: @now + 600), /directly acks/)
    refuse(beat(ack: [first.digest], ts: @now + 479), /at least 480 seconds/)
    accept(beat(ack: [first.digest, between.digest], ts: @now + 480))
  end

  # A record that acknowledged only an old heartbeat cannot be joined once the
  # publisher has beaten 256 times past it.
  def test_no_history_holds_a_record_and_the_heartbeat_that_orphaned_it
    beats = [accept(beat(ack: [@carol], ts: @now))]
    stale = accept(post("carol", @carol, ack: [beats.first.digest], scores: rating("left behind")))
    257.times { beats << accept(beat(ack: [beats.last.digest], ts: @now += 480)) }

    joined_in_time = post("tim", tim, ack: [stale.digest, beats[255].digest])
    accept(joined_in_time)
    refuse(post("tim", tim, ack: [stale.digest, beats[256].digest], ts: @now + 1), /orphaned/)
  end

  # The same, where the publisher's heartbeats forked early: they are no
  # longer one line, and the rule still holds.
  def test_no_history_holds_an_orphaned_record_after_its_publishers_heartbeats_forked
    beats = [accept(beat(ack: [@carol], ts: @now))]
    stale = accept(post("carol", @carol, ack: [beats.first.digest], scores: rating("left behind")))
    accept(beat(ack: [beats.first.digest], ts: @now + 500)) # a twin of the next one
    257.times { beats << accept(beat(ack: [beats.last.digest], ts: @now += 480)) }
    refute_equal Float::INFINITY, @store.first_fork(@bob)

    accept(post("tim", tim, ack: [stale.digest, beats[255].digest]))
    refuse(post("tim", tim, ack: [stale.digest, beats[256].digest], ts: @now + 1), /orphaned/)
  end
end
