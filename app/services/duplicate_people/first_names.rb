module DuplicatePeople
  # Whether two first names could belong to one runner. Unknown counts as related, since this only ever rules a match
  # out: the names share a word ("Mary" and "Mary Deane"), one is an initial of the other ("E.R." and "Eric"), one
  # starts the other ("Sam" and "Samuel"), or both are in a group of common nicknames ("Bob" and "Robert").
  module FirstNames
    NICKNAME_GROUPS = [
      %w[robert bob bobby rob robbie bert],
      %w[william bill billy will willy liam],
      %w[james jim jimmy jamie],
      %w[john jack johnny jon],
      %w[richard rick ricky rich dick],
      %w[michael mike mikey mick mickey],
      %w[elizabeth liz lizzie beth betsy betty eliza libby],
      %w[margaret maggie meg peggy marge],
      %w[katherine catherine kathryn kate katie kathy cathy kat kay],
      %w[jennifer jen jenny],
      %w[christopher chris kit],
      %w[christine christina chris tina],
      %w[thomas tom tommy],
      %w[joseph joe joey],
      %w[edward ed eddie ted ned],
      %w[theodore ted teddy theo],
      %w[charles charlie chuck],
      %w[alexander alex xander],
      %w[alexandra alex sandra lexi],
      %w[andrew andy drew],
      %w[nicholas nick nicky],
      %w[steven stephen steve],
      %w[jeffrey geoffrey jeff],
      %w[patrick pat paddy],
      %w[patricia pat patty trish tricia],
      %w[susan sue susie suzanne],
      %w[deborah debra deb debbie],
      %w[rebecca becky becca],
      %w[victoria vicky tori],
      %w[zachary zach zack],
      %w[jonathan jon jonny nathan nate],
      %w[nathaniel nathan nate nat],
      %w[lawrence larry],
      %w[gerald gerry jerry],
      %w[jacob jake],
      %w[joshua josh],
      %w[peter pete],
      %w[henry hank harry],
      %w[harold harry hal],
      %w[mary molly polly mae],
      %w[ann anne anna annie nancy],
      %w[eleanor ellie nell],
      %w[francis frank fran],
      %w[frances fran frannie],
      %w[eugene gene],
    ].freeze
    NICKNAMES = NICKNAME_GROUPS.each_with_object(Hash.new { |hash, name| hash[name] = Set.new }) do |group, index|
      group.each { |name| index[name].merge(group) }
    end.freeze

    module_function

    # @param first_a [String, nil]
    # @param first_b [String, nil]
    # @return [Boolean]
    def related?(first_a, first_b)
      words_a = words(first_a)
      words_b = words(first_b)
      return true if words_a.empty? || words_b.empty?

      words_a.product(words_b).any? { |a, b| words_related?(a, b) }
    end

    def words(raw)
      raw.to_s.downcase.split(/[^a-z]+/).compact_blank
    end

    def words_related?(word_a, word_b)
      short, long = [word_a, word_b].minmax_by(&:length)
      return short == long[0] if short.length == 1

      long.start_with?(short) || NICKNAMES.fetch(word_a, Set.new).include?(word_b)
    end
  end
end
