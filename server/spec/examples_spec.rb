# frozen_string_literal: true

require_relative "spec_helper"
require "agnostic/accounts"

# docs/project/rules/v0.001-examples.md is the rules in bytes. Every record in
# it is valid under the rules it is an example of, so this server must accept
# each one -- except the release that builds on another release, whose rules
# (v0.002) this server does not implement and so cannot check.
class ExamplesSpec < Minitest::Test
  include ChainHelpers

  def setup = setup_chain

  def test_the_server_accepts_every_example_whose_rules_it_implements
    results = Examples.records.drop(1).map { |r| [r, @ingest.submit(r)] }
    refused = results.reject { |_, result| result.status == :accepted }

    assert_equal 1, refused.size, refused.map { |r, x| "#{r.digest[0, 8]}: #{x.problems.inspect}" }.join("\n")
    record, result = refused.first
    assert_equal "reputablechat:release:v0.003", record["type"]
    assert_match(/does not implement/, result.problems.first)
  end

  def test_the_example_chain_is_read_in_full
    assert_operator Examples.records.size, :>, 30
  end

  # Exactly one example signs with a key a change superseded: the thief still
  # signing after Dana moved her working key.
  def test_one_example_contests_a_key_change_and_only_one
    load_examples
    contests = @store.db[:records].where(Sequel.like(:facts, '%"contests":[%')).select_map(:signer)
    assert_equal [pub("dana-thief")], contests
  end

  # A checker that has quietly stopped looking accepts everything, so records
  # written to break one rule each must be refused, and for that rule.
  def test_each_broken_example_is_refused_for_the_rule_it_breaks
    load_examples
    expected = { "early" => /480 seconds/, "unsorted" => /sorted/, "unbalanced" => /spends 99 and makes 98/,
                 "overlong-file" => /at most 255 bytes/, "file-control-character" => /a name that is Text/,
                 "message" => /type must be/, "app-label" => /nothing further/,
                 "undefined-field" => /carries note/, "content-in-body" => /is empty/, "undefined-notice" => /requires kind/ }

    assert_equal expected.keys.sort, Examples.broken.keys.sort
    Examples.broken.each { |name, record| refuse(record, expected.fetch(name)) }
  end

  # The states the examples describe in prose. Dana's change is confirmed; the
  # thief's change it superseded and acknowledged is neither confirmed nor
  # void, since her change does not rely on it and nothing disputed it: it is
  # valid, and its key obsolete. The thief's attestation, which contested hers,
  # is void. Of Alice's double spend the payment stands and the other spend is void.
  # Alice's earlier working-key change is in the history of the change her
  # quorum named, but that one is signed with her master key and does not
  # rely on it: it stays valid, its key obsolete, and the release she signed
  # with that key is untouched.
  def test_the_states_the_examples_describe
    load_examples
    accounts = Agnostic::Accounts.new(store: @store, genesis: @genesis)
    state = ->(prefix) { accounts.state(Examples.records.find { |r| r.digest.start_with?(prefix) }.digest) }

    assert_equal "valid", state.call("314f5fc3"), "the thief's key change, which Dana's acknowledges but does not rely on"
    assert_equal "void", state.call("da7cdfc7"), "the thief's attestation"
    assert_equal "confirmed", state.call("4c608b97"), "Dana's key change"
    assert_equal "confirmed", state.call("b852d06b"), "Alice's payment"
    assert_equal "void", state.call("8f37c292"), "Alice's second spend"
    assert_equal "void", state.call("46072ae0"), "the change made with Alice's stolen master key"
    assert_equal "valid", state.call("e0ce1799"), "Alice's earlier change, which the named one does not rely on"
    assert_equal "valid", state.call("ae75e037"), "the release Alice signed with that change's key"
  end
end
