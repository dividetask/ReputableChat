# frozen_string_literal: true

require "bigdecimal"
require "set"
require_relative "canonical"
require_relative "formats"
require_relative "keys"
require_relative "record"
require_relative "view"

module Agnostic
  # docs/project/rules/v0.001.md, enforced. Each check names the section it
  # comes from; the wording of the rules lives there and only there.
  #
  # A record is checked in two passes. The first needs nothing but the record.
  # The second needs its history, so it runs only once every record it
  # acknowledges is held here; until then the record is missing parents rather
  # than invalid.
  class Rules
    VERSION = "v0.001"
    TYPES = %w[attestation heartbeat identity notice release].freeze
    TYPE_PART = /\A[a-z0-9.-]{1,32}\z/

    ACK_RECORDS = 16
    HEARTBEAT_ACK_BYTES = 1_048_576
    LIST_RECORDS = 256
    ADJUDICATORS = 16
    SCORE_BYTES = 1_048_576
    # Sections 3 and 4: what any record may hold, and what each type adds. A
    # field in neither makes the record invalid, so that nobody can put on
    # every server what the rules give no use.
    COMMON_FIELDS = %w[type id pubkey mpubkey ack body ts endorse].freeze
    TYPE_FIELDS = {
      "identity" => %w[title file url epubkey adjudicators transfer],
      "attestation" => %w[scores derived transfer],
      "notice" => %w[kind target transfer],
      "heartbeat" => [],
      "release" => %w[rules transfer]
    }.freeze
    NOTICE_KINDS = %w[compromised key-change master-key-change quorum].freeze
    KEY_CHANGES = %w[key-change master-key-change].freeze
    HEARTBEAT_FLOOR = 480
    SPLIT_BEATS = 256
    QUORUM_BEATS = 6
    TRANSFER_FIELDS = %w[currency in out].freeze

    Verdict = Struct.new(:problems, :missing) do
      def valid? = problems.empty? && missing.empty?
    end

    attr_reader :store, :genesis

    # genesis: the Record this chain starts from.
    def initialize(store:, genesis:)
      @store = store
      @genesis = genesis
    end

    # On success the record carries what the store keeps beside it: the key
    # that signed it, the account it is about, its heartbeat count, and facts
    # later checks read rather than recompute.
    def check(record)
      problems = []
      structure(record, problems)
      return Verdict.new(problems, []) unless problems.empty?

      missing = record.ack.reject { |h| store.known?(h) }
      return Verdict.new([], missing) unless missing.empty?

      history(record, problems)
      Verdict.new(problems, [])
    rescue Canonical::NotCanonical => e
      Verdict.new([e.message], [])
    end

    # --- the record alone -----------------------------------------------------------

    def structure(record, problems)
      return problems.push("a record is a payload string and a signature string, neither holding a newline") unless record.digest

      record.fields
      problems.push("signature is not 64 bytes of base64url") unless Keys.signature?(record.signature)
      common(record, problems)
      return unless problems.empty?

      send(:"#{record.kind}_structure", record, problems)
      transfer_structure(record, problems) if record.key?("transfer")
      signed(record, problems) if problems.empty?
    end

    # Section 3.
    def common(record, problems)
      type(record, problems)
      return unless problems.empty?

      if record.first_declaration?
        problems.push("a first identity declaration must carry pubkey") unless record.key?("pubkey")
      else
        problems.push("id must be an account ID") unless Formats.record_hash?(record["id"])
      end
      %w[pubkey mpubkey].each do |field|
        problems.push("#{field} must be a signing key") if record.key?(field) && !Formats.signing_key?(record[field])
      end
      problems.push("a record must carry pubkey, mpubkey or both") unless record.key?("pubkey") || record.key?("mpubkey")
      ack(record, problems)
      problems.push("body must be Text of at most 16,000 bytes") unless Formats.text?(record["body"], max: 16_000)
      problems.push("ts must be a timestamp") unless Formats.timestamp?(record["ts"])
      rules_field(record, problems)
      defined_fields(record, problems)
      record_lists(record, problems)
    end

    def defined_fields(record, problems)
      extra = record.fields.keys - COMMON_FIELDS - TYPE_FIELDS.fetch(record.kind)
      extra -= %w[rules] # judged by rules_field
      return if extra.empty?

      problems.push("a record of type #{record.kind} carries #{extra.sort.join(', ')}, beyond what it may hold")
    end

    def type(record, problems)
      parts = record.type_parts
      unless Formats.text?(record["type"], min: 1, max: 128) && parts.size == 3 && parts[0] == "reputablechat" &&
             parts[1..].all? { |p| p.match?(TYPE_PART) } && TYPES.include?(parts[1])
        return problems.push("type must be reputablechat:<record type>:<rules version> and nothing further")
      end
      if record.release?
        problems.push("a release carries a rules version other than the one it follows") if record.version == VERSION
      elsif record.version != VERSION
        problems.push("rules version #{record.version} is not one this server implements (#{VERSION})")
      end
    end

    def ack(record, problems)
      ack = record["ack"]
      return problems.push("ack must be a sorted list of record hashes with no duplicates") unless
        ack.is_a?(Array) && ack.all? { |h| Formats.record_hash?(h) } && Formats.strictly_sorted?(ack)

      if record.heartbeat?
        problems.push("a heartbeat's ack must fit in 1,048,576 bytes") if Canonical.dump(ack).bytesize > HEARTBEAT_ACK_BYTES
      elsif ack.size > ACK_RECORDS
        problems.push("ack names #{ack.size} records, over the limit of #{ACK_RECORDS}")
      end
      problems.push("only the genesis record has an empty ack") if ack.empty? && record.digest != genesis.digest
    end

    def rules_field(record, problems)
      genesis = record.digest == self.genesis.digest
      if record.release? || genesis
        problems.push("rules must be Text of 1 to 64,000 bytes") unless Formats.text?(record["rules"], min: 1, max: 64_000)
      elsif record.key?("rules")
        problems.push("only the genesis record and releases carry rules")
      end
    end

    def record_lists(record, problems)
      %w[target endorse].each do |field|
        next unless record.key?(field)

        problems.push("#{field} must be a sorted list of at most 256 record hashes with no duplicates") unless
          Formats.hash_list?(record[field], max: LIST_RECORDS)
      end
    end

    # Sections 4 and 5: a body has a use on an identity declaration, a key
    # change and a release, and is empty everywhere else.
    def empty_body(record, problems)
      what = record.kind == "notice" ? "#{record['kind']} notice" : record.kind
      problems.push("the body of this record (#{what}) is empty") unless record["body"] == ""
    end

    # Section 4.
    def identity_structure(record, problems)
      if record.key?("title") && !Formats.text?(record["title"], min: 1, max: 64)
        problems.push("an identity declaration's title, its handle, must be 1 to 64 bytes")
      end
      if record.key?("file")
        files = record["file"]
        problems.push("file, the avatar, must be a list of one file: a SHA-256, a dot and a name that is Text, " \
                      "at most 255 bytes in all") unless files.is_a?(Array) && files.size == 1 && Formats.file?(files.first)
      end
      if record.key?("url") && !(Formats.text?(record["url"], min: 1, max: 2_048) && !record["url"].match?(/[[:space:]]/))
        problems.push("url must be Text of 1 to 2,048 bytes with no whitespace")
      end
      problems.push("epubkey must be an encryption key") if record.key?("epubkey") && !Formats.encryption_key?(record["epubkey"])
      return unless record.key?("adjudicators")

      list = record["adjudicators"]
      problems.push("adjudicators must list at most 16 account IDs with no duplicates") unless
        list.is_a?(Array) && list.size <= ADJUDICATORS && list.all? { |a| Formats.record_hash?(a) } && list.uniq.size == list.size
    end

    def attestation_structure(record, problems)
      empty_body(record, problems)
      return problems.push("an attestation requires scores") unless record["scores"].is_a?(Hash)

      %w[scores derived].each do |field|
        next unless record.key?(field)
        next problems.push("#{field} must be a map of account ID to rating") unless record[field].is_a?(Hash)

        record[field].each do |account, score|
          next if Formats.record_hash?(account) && score?(score)

          problems.push("#{field} entry #{account.to_s[0, 16]} must be an account ID holding reputation and trust, " \
               "each a decimal from -1 to +1")
        end
      end
      size = %w[scores derived].sum { |f| record.key?(f) ? Canonical.dump(record[f]).bytesize : 0 }
      problems.push("scores and derived together exceed #{SCORE_BYTES} bytes") if size > SCORE_BYTES
    end

    def score?(score)
      score.is_a?(Hash) && score.keys.sort == %w[reputation trust] &&
        score.values.all? { |v| Formats.decimal?(v) && Formats.decimal(v).abs <= 1 }
    end

    # Section 5.
    def notice_structure(record, problems)
      kind = record["kind"]
      return problems.push("a notice requires kind, one of #{NOTICE_KINDS.join(', ')}") unless NOTICE_KINDS.include?(kind)

      if KEY_CHANGES.include?(kind)
        problems.push("a #{kind} notice's body is the new key and nothing else") unless Formats.signing_key?(record["body"])
        problems.push("a #{kind} notice carries target, beyond what it may hold") if record.key?("target")
      else
        empty_body(record, problems)
        problems.push("a #{kind} notice requires target, naming at least one record") if record.target.empty?
      end
    end

    # Section 9: a release's rules are checked with the common fields.
    def release_structure(_record, _problems); end

    # Section 8.
    def heartbeat_structure(record, problems) = empty_body(record, problems)

    # Section 6.
    def transfer_structure(record, problems)
      t = record["transfer"]
      return problems.push("transfer must be an object") unless t.is_a?(Hash)
      return problems.push("transfer may hold only currency, in and out") unless (t.keys - TRANSFER_FIELDS).empty?
      return problems.push("transfer must hold in, out or both") unless t.key?("in") || t.key?("out")
      return problems.push("transfer names a currency exactly when it spends: currency and in go together") unless
        t.key?("currency") == t.key?("in")

      problems.push("transfer currency must be an account ID") if t.key?("currency") && !Formats.record_hash?(t["currency"])
      if t.key?("in") && !Formats.hash_list?(t["in"], min: 1, max: LIST_RECORDS)
        problems.push("transfer in must be a sorted list of 1 to 256 record hashes with no duplicates")
      end
      return unless t.key?("out")

      out = t["out"]
      return problems.push("transfer out must hold 1 to 256 outputs") unless out.is_a?(Array) && out.size.between?(1, LIST_RECORDS)

      valid = out.all? do |o|
        o.is_a?(Hash) && o.keys.sort == %w[to value] && Formats.record_hash?(o["to"]) &&
          Formats.decimal?(o["value"]) && Formats.decimal(o["value"]).positive?
      end
      return problems.push("each output holds value, a decimal greater than zero, and to, an account ID") unless valid

      problems.push("transfer out must be sorted by to, with no two to the same account") unless
        Formats.strictly_sorted?(out.map { |o| o["to"] })
    end

    # Section 2: the signature verifies against pubkey or mpubkey.
    def signed(record, problems)
      fields = %w[pubkey mpubkey].select do |field|
        record.key?(field) && Keys.verify(record[field], record.signature, record.payload)
      end
      return problems.push("the signature verifies against no key the record carries") if fields.empty?

      record.facts["verified"] = fields
    end

    # --- the record and its history ---------------------------------------------------

    def history(record, problems)
      return genesis_facts(record) if record.digest == genesis.digest

      histories = Histories.new(store)
      view = View.of(record, store: store, histories: histories, genesis: genesis.digest)
      acked = store.fetch_many(record.ack)

      ack_versions(record, acked, problems)
      account(record, view, problems)
      return unless problems.empty?

      signer(record, view, problems)
      return unless problems.empty?

      record.subject = record.account
      problems.push("endorse names a record outside its history") unless record.endorse.all? { |h| view.include?(h) }
      notice(record, view, problems) if record.kind == "notice"
      transfer(record, view, problems) if record.transfer
      endorsed_spends(record, view, problems) unless record.endorse.empty?
      heartbeat(record, view, problems) if record.heartbeat?
      split(record, view, problems)
      record.facts.delete("verified")
    end

    def genesis_facts(record)
      record.signer_field = record.facts.delete("verified").first
      record.signer = record[record.signer_field]
      record.subject = record.account
    end

    # Section 9: every record named shares this record's
    # version, except that a release names records of the version before it.
    # The newest rules any record here acknowledges are therefore its own.
    def ack_versions(record, acked, problems)
      expected = record.release? ? VERSION : record.version
      wrong = acked.reject { |r| r.version == expected }
      return if wrong.empty?

      if record.release?
        problems.push("a release following rules #{wrong.first.version}, which this server does not implement")
      else
        problems.push("a record of #{record.version} acks a record of #{wrong.first.version}")
      end
    end

    # Section 3, id: the first declaration it names is in its history.
    def account(record, view, problems)
      return if record.first_declaration?

      first = view.include?(record["id"]) ? store.fetch(record["id"]) : nil
      return problems.push("id names no first identity declaration in this record's history") unless first&.first_declaration?

      relies(record, first.digest)
    end

    # Section 5: which keys may sign, and when signing contests.
    def signer(record, view, problems)
      verified = record.facts["verified"]
      if record.first_declaration?
        field = verified.first
      else
        keys = view.keys(record.account)
        field = verified.find { |f| keys.allowed(f).include?(record[f]) }
        unless field
          return problems.push("signed with a key that is neither the account's last confirmed key nor a tentative change's")
        end

        key = record[field]
        relies(record, *keys.introduced(field, key))
        # The changes it contests: the newest of this kind, whose key it is not
        # signing with. Kept by hash, so a quorum can settle the contest by
        # naming either side.
        unless keys.current(field).include?(key)
          record.facts["contests"] = keys.current_changes(field).map(&:digest)
        end
      end
      record.signer_field = field
      record.signer = record[field]
    end

    # Section 5.
    def notice(record, view, problems)
      case record.notice_kind
      when "compromised" then compromised(record, view, problems)
      when "key-change", "master-key-change" then key_change(record, view, problems)
      when "quorum" then quorum(record, view, problems)
      end
    end

    def compromised(record, view, problems)
      named = store.fetch_many(record.target)
      unless named.size == record.target.size && record.target.all? { |h| view.include?(h) }
        return problems.push("a compromised notice names records outside its history")
      end

      accounts = named.map(&:account).uniq
      return problems.push("a compromised notice names records of more than one account") unless accounts.size == 1

      subject = accounts.first
      record.subject = subject
      return if record.account == subject || view.adjudicators(subject).include?(record.account)

      problems.push("a compromised notice is signed by the account or one of its adjudicators")
    end

    def key_change(record, view, problems)
      keys = view.keys(record.account)
      field = KeyState::FIELDS.fetch(record.notice_kind)
      record.facts["replaced"] = keys.current(field)
      if field == "mpubkey"
        return if record.signer_field == "mpubkey" && keys.current("mpubkey").include?(record.signer)

        problems.push("a master key change is signed with the current master key")
      else
        return if keys.current(record.signer_field).include?(record.signer)

        problems.push("a key change is signed with one of the account's current keys")
      end
    end

    # A quorum names records of one account -- its own, or compromised
    # notices about it -- no two of them conflicting and none already void,
    # and each must pass the master key and the count. It must confirm
    # something not already confirmed. The account posts it, with a key the
    # quorum does not void or make obsolete; an account with a record relying
    # on what it settles may post it once six heartbeats of one author hold
    # every endorsement it counts.
    def quorum(record, view, problems)
      named = record.target.map { |h| view.include?(h) && store.fetch(h) }
      return problems.push("a quorum names records in its history") unless named.all?

      subjects = named.map(&:subject).uniq
      return problems.push("a quorum names records of one account") unless subjects.size == 1

      subject = subjects.first
      record.subject = subject
      disputes = view.disputes(subject)
      return problems.push("a quorum names a record that is already void") if named.any? { |n| disputes.void?(n.digest) }
      if named.combination(2).any? { |a, b| disputes.conflict?(a.digest, b.digest) }
        return problems.push("a quorum names two records that conflict")
      end

      counted = named.flat_map do |n|
        master_only(n, view, disputes, problems)
        count(record, n, view, disputes, problems)
      end
      return unless problems.empty?

      after = Disputes.new(view, subject, extra: record)
      fresh = after.confirmed - disputes.confirmed
      return problems.push("a quorum confirms something not already confirmed") if fresh.empty?
      if fresh.any? { |h| disputes.undecided_spend?(h) }
        return problems.push("a quorum confirms neither of two spends of an output until the issuer chooses")
      end

      quorum_author(record, view, subject, disputes, after, counted.uniq, problems)
    end

    def quorum_author(record, view, subject, before, after, endorsements, problems)
      if record.account == subject
        keys = KeyState.new(view, subject, disputes: after)
        return if keys.allowed(record.signer_field).include?(record.signer)

        return problems.push("a quorum is signed with a key the quorum does not void or make obsolete")
      end

      settled = before.all.map(&:digest).select { |h| !before.settled?(h) && after.settled?(h) }
      relying = view.records_of(record.account).any? { |r| (Array(r.facts["relies"]) & settled).any? }
      unless relying
        return problems.push("a quorum is posted by its account, or by an account with a record relying on what it settles")
      end
      return if six_heartbeats?(view, endorsements)

      problems.push("an account other than the quorum's posts it only once six heartbeats of one author hold " \
                    "every endorsement it counts")
    end

    # Six heartbeats of one author hold every endorsement: below a fork, the
    # sixth-newest in this history holding them means the five after it do.
    def six_heartbeats?(view, endorsements)
      store.heartbeat_authors.any? do |author|
        newest = view.newest_beat(author)
        next false unless newest && newest >= QUORUM_BEATS

        view.within(store.beats_at(author, newest - QUORUM_BEATS + 1)).any? do |beat|
          view.histories.of(beat.digest).among(endorsements).size == endorsements.size
        end
      end
    end

    # The master key prevails through the quorum: once a master-signed key
    # change is in dispute, only what the master key reached can be named --
    # or an adjudicator's compromised notice against what it did not reach,
    # since an adjudicator has no key of the account's to sign with.
    def master_only(named, view, disputes, problems)
      master_changes = KeyState::FIELDS.keys.flat_map do |kind|
        view.records_of(named.subject, kind: "notice", notice_kind: kind)
      end.select { |c| c.signer_field == "mpubkey" }
      replaced = master_changes.flat_map { |c| Array(c.facts["replaced"]) }
      triggered = disputes.records.any? do |r|
        (KeyState::FIELDS.key?(r.notice_kind) && r.signer_field == "mpubkey") || replaced.include?(r.signer)
      end
      return unless triggered

      reached = ->(r) { r.signer_field == "mpubkey" || master_changes.any? { |c| c["body"] == r.signer } }
      if named.account == named.subject
        return if reached.call(named)
      elsif store.fetch_many(named.target).none?(&reached)
        return
      end

      problems.push("with a master-signed key change in dispute, a quorum names only what the master key signed or introduced, " \
                    "or an adjudicator's notice against what it did not")
    end

    def count(record, named, view, disputes, problems)
      group = [named] + disputes.conflicting_with(named)
      adjudicators = view.adjudicators(named.subject)
      doubled = adjudicators.select do |a|
        group.count { |g| view.endorsers(g.digest).any? { |e| e.account == a } } > 1
      end
      counted = adjudicators - doubled
      endorsements = store.fetch_many(record.endorse)
                          .select { |e| e.endorse.include?(named.digest) && counted.include?(e.account) }
      endorsing = endorsements.map(&:account).uniq
      return endorsements.map(&:digest) if !counted.empty? && endorsing.size * 2 > counted.size

      problems.push("a quorum needs more than half of the account's adjudicators to have endorsed each record it " \
                    "names (#{endorsing.size} of #{counted.size} for #{named.digest[0, 8]})")
      []
    end

    # Section 7: a record relies on another when it would not be valid without
    # it. Noted as the check finds it, for a quorum to confirm with it.
    def relies(record, *hashes)
      record.facts["relies"] = (Array(record.facts["relies"]) | hashes.compact).sort
    end

    # Section 6.
    def transfer(record, view, problems)
      t = record.transfer
      currency = Currency.of(record)
      issues = Currency.issues?(record)
      record.facts["issues"] = true if issues && record.kind == "identity"
      unless view.currency?(currency) || record.facts["issues"]
        return problems.push("the transfer moves #{currency[0, 8]}, which is not a currency as seen by this record")
      end
      if issues && record.kind != "identity"
        relies(record, *view.records_of(record.account, kind: "identity").select { |r| r.facts["issues"] }.map(&:digest))
      end

      Array(t["out"]).each do |o|
        next if o["to"] == record.account

        declaration = view.include?(o["to"]) ? store.fetch(o["to"]) : nil
        problems.push("an output pays an account that is not in this record's history") unless declaration&.first_declaration?
      end
      spend(record, view, currency, problems) if t.key?("in")
    end

    def spend(record, view, currency, problems)
      total = BigDecimal("0")
      record.transfer["in"].each do |hash|
        source = view.include?(hash) && store.fetch(hash)
        value = source && Currency.output_to(source, record.account)
        next problems.push("the transfer spends an output that is not in its history or not its own") unless value
        next problems.push("the transfer spends an output of another currency") unless Currency.of(source) == currency
        next problems.push("the transfer spends an output already spent in its history") unless
          view.spenders(hash, record.account).empty?

        relies(record, hash)
        total += value
      end
      return unless record.transfer.key?("out")

      made = record.transfer["out"].sum(BigDecimal("0")) { |o| BigDecimal(o["value"]) }
      problems.push("the transfer spends #{Formats.write(total)} and makes #{Formats.write(made)}") unless made == total
    end

    # Section 6, double spends: no record endorses both spends, nor a spend
    # once the issuer has chosen the other.
    def endorsed_spends(record, view, problems)
      spends = store.fetch_many(record.endorse).select { |r| r.transfer&.key?("in") }
      spends.each do |spend|
        spend.transfer["in"].each do |output|
          others = view.spenders(output, spend.account).reject { |r| r.digest == spend.digest }
          next if others.empty?
          if others.any? { |o| record.endorse.include?(o.digest) }
            return problems.push("the record endorses both spends of one output")
          end

          source = store.fetch(output)
          issuer = source && Currency.of(source)
          chosen = others.any? do |other|
            view.endorsers(other.digest).any? do |e|
              e.account == issuer && !view.as_seen_by(e.digest).disputed?(issuer)
            end
          end
          return problems.push("the record endorses a spend after the issuer chose the other") if chosen
        end
      end
    end

    # Section 8.
    def heartbeat(record, view, problems)
      latest = view.newest_beat(record.account)
      previous = latest ? view.within(store.beats_at(record.account, latest)) : []
      previous.each do |prev|
        if prev.version == record.version && !record.ack.include?(prev.digest)
          problems.push("a heartbeat directly acks its author's previous heartbeat")
        end
        if record.ts - prev.ts < HEARTBEAT_FLOOR
          problems.push("a heartbeat comes at least #{HEARTBEAT_FLOOR} seconds after its author's previous one " \
               "(this is #{record.ts - prev.ts})")
        end
      end
      record.beat_index = (latest || 0) + 1
    end

    # Section 8: no history holds both a record and a heartbeat that
    # orphaned it.
    def split(_record, view, problems)
      store.heartbeat_authors.each do |author|
        newest = view.hashes.newest_beat(author)
        next unless newest && newest > SPLIT_BEATS

        if newest < view.histories.first_fork(author)
          orphaned = orphaned_since(view, author, newest)
          next unless orphaned

          return problems.push("the history holds #{orphaned[0]} and #{orphaned[1]}, a heartbeat that orphaned it")
        end
        split_in_full(view, author, problems)
        return unless problems.empty?
      end
    end

    # The author's heartbeats are one line up to the newest in this history,
    # top, so a record outside top's history is orphaned exactly when it does
    # not hold the heartbeat 255 before top: the one 256 past it is then in
    # the history and does not hold it. Only records outside top's history
    # are looked at, walking back from the acks, and the walk stops at any
    # record that holds top itself: that record was checked against this
    # same top when it was stored, so nothing behind it is orphaned by it.
    # Returns [orphaned record, orphaning heartbeat], or nil.
    def orphaned_since(view, author, newest)
      histories = view.histories
      top = store.beat_at(author, newest)
      bar = store.beat_at(author, newest - (SPLIT_BEATS - 1))
      covered = histories.of(top)
      seen = Set.new([top])
      frontier = view.hashes.seeds.reject { |h| covered.include?(h) }
      until frontier.empty?
        nxt = []
        frontier.each do |hash|
          next unless seen.add?(hash)

          held = histories.of(hash)
          next if held.include?(top)

          unless held.include?(bar)
            beat = held.newest_beat(author) || 1
            return [hash, store.beat_at(author, beat + SPLIT_BEATS)]
          end
          nxt.concat(store.acks_of(hash))
        end
        frontier = nxt.uniq.reject { |h| seen.include?(h) || covered.include?(h) }
      end
    end

    # The same rule, listing the history in full: for an author whose
    # heartbeats have forked, where one line of them cannot be assumed.
    def split_in_full(view, author, problems)
      beats = view.records_of(author, kind: "heartbeat")
      top = beats.max_by(&:beat_index)
      covered = view.histories.of(top.digest).to_set
      (view.hashes.to_set - covered - [top.digest]).each do |hash|
        held = view.histories.of(hash)
        newest = beats.select { |b| held.include?(b.digest) }.map(&:beat_index).max || 1
        orphaner = beats.find { |b| b.beat_index == newest + SPLIT_BEATS }
        next unless orphaner && !view.histories.of(orphaner.digest).include?(hash)

        return problems.push("the history holds #{hash} and #{orphaner.digest}, a heartbeat that orphaned it")
      end
    end
  end
end
