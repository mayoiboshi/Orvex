# Explicit dev-only addition; never opens the stable project or Pods project.
require 'xcodeproj'
require 'pathname'
require 'digest'
root=Pathname.new(__dir__).parent.parent
variant=ENV.fetch('ORVEX_MODERN_DEV_VARIANT','sample')
out_name={'sample'=>'modern-rn-dev','stock-no-sub'=>'modern-rn-stock-dev','ass-fixture'=>'modern-rn-ass-dev','real-local'=>'modern-rn-real-local'}[variant]
abort 'Unknown isolated developer variant' unless out_name
ass_build=ENV.fetch('ORVEX_ASS_DEV_BUILD','1')
abort 'Unsupported ASS dev build' unless %w[1 2 3 4 5 6 7 8 9 10].include?(ass_build) && (variant=='ass-fixture' || ass_build=='1')
out_name+="-b#{ass_build}" if variant=='ass-fixture' && ass_build!='1'
out=root.join('build',out_name)
unless variant=='real-local'
 sample=Pathname.new(ENV.fetch(variant=='ass-fixture' ? 'ORVEX_ASS_FIXTURE_RESOURCE' : 'ORVEX_CONTROLLED_SAMPLE'))
 expected=variant=='ass-fixture' ? 'e24b8b98ba79fe573fda6402b779ff4597d773feda08a8056f9f26d0433f76f2' : '114f5fa5b1887e1378d04c7a4b56a5070b69866569a61e2da6390c95a4563069'
 abort 'Unreviewed synthetic media' unless Digest::SHA256.file(sample).hexdigest==expected
end
path=out.join('OrvexModernDev.xcodeproj')
p=Xcodeproj::Project.open(path.to_s);t=p.targets.find{|x|x.name=='OrvexModernDev'}
abort 'Wrong dev target' unless t && p.targets.length==1
source=root.join('prototypes/modern-rn-adapter/OrvexPiPPresentation.mm').to_s
unless t.source_build_phase.files_references.any?{|f|f.real_path.to_s==source}
 t.source_build_phase.add_file_reference(p.main_group.new_file(source))
end
if sample && !t.resources_build_phase.files_references.any?{|f|f.real_path.to_s==sample.to_s}
 t.resources_build_phase.add_file_reference(p.main_group.new_file(sample.to_s))
end
p.save
puts "Isolated #{variant} dev target consumes broker#{sample ? ' and hash-fixed synthetic sample' : ' without bundled media'}"
