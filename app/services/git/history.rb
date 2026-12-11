module Git
  class History
    def initialize(project)
      @project = project
    end

    def call
      return [] unless @project.mounted?

      LocalRepository.open(@project.mounted_source) do |repository|
        rows = repository.capture("log", "-n", "200", "--no-decorate", "--format=%H%x00%aI%x00%s", repository.head, "--")
        completed = @project.snapshots.ready.where(duplicate_of_id: nil).where.not(revision: nil)
          .order(created_at: :desc).group_by(&:revision)
        rows.each_line.map do |line|
          sha, date, subject = line.delete_suffix("\n").split("\0", 3)
          unit = completed[sha]&.first
          {
            commit_sha: sha, authored_at: Time.iso8601(date).utc.iso8601,
            subject: subject.to_s.force_encoding(Encoding::UTF_8).scrub.first(200),
            snapshot_id: unit&.id, language_stats: unit&.stats&.fetch("language_stats", {})
          }
        end
      end || []
    end
  end
end
