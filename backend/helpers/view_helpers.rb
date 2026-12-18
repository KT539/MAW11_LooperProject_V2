module ViewHelpers
  # escapes a value before writing it in the HTML
  def h(value)
    Rack::Utils.escape_html(value.to_s)
  end

  # date and time with the offset of the server's time zone, e.g. 2026-10-29 09:01:00 UTC+1
  def format_local_datetime(datetime)
    offset = datetime.strftime('%:::z').sub(/\A([+-])0/, '\1')
    "#{datetime.strftime('%Y-%m-%d %H:%M:%S')} UTC#{offset}"
  end
end
