namespace :infotable do
  desc "Write app/assets/builds/tailwind/infotable.css (the gem's Tailwind sources) for a Tailwind build without tailwindcss-rails"
  task :tailwind_sources do
    path = Rails.root.join("app/assets/builds/tailwind/infotable.css")
    path.dirname.mkpath
    path.write(Infotable.tailwind_sources_css)
    puts "Wrote #{path.relative_path_from(Rails.root)}"
  end
end
