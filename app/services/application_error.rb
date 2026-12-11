class ApplicationError < StandardError
  attr_reader :code, :status, :details

  def initialize(code, message, status: :unprocessable_content, details: {})
    @code = code
    @status = status
    @details = details
    super(message)
  end
end
