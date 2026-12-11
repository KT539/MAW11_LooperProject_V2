module ViewHelpers
  def h(value)
    Rack::Utils.escape_html(value.to_s)
  end

  def format_local_datetime(datetime)
    offset = datetime.strftime('%:::z').sub(/\A([+-])0/, '\1')
    "#{datetime.strftime('%Y-%m-%d %H:%M:%S')} UTC#{offset}"
  end
end
