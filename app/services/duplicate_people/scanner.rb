module DuplicatePeople
  class Scanner
    Result = Struct.new(:found, :added, :removed, keyword_init: true)

    def self.perform
      new.perform
    end

    def perform
      Result.new(**connection.exec_query(DuplicatePersonPairQuery.scan).first.symbolize_keys)
    end

    delegate :connection, to: ActiveRecord::Base, private: true
  end
end
