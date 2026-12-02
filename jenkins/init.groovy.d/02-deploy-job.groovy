// สร้าง/อัปเดต job "auramatch-deploy" ให้อัตโนมัติทุกครั้งที่ Jenkins start
// กด "Build Now" -> ดึง branch main แล้ว deploy
import jenkins.model.Jenkins
import hudson.model.ParametersDefinitionProperty
import hudson.plugins.git.BranchSpec
import hudson.plugins.git.GitSCM
import org.jenkinsci.plugins.workflow.job.WorkflowJob
import org.jenkinsci.plugins.workflow.cps.CpsScmFlowDefinition

def j = Jenkins.get()
def repo = System.getenv('REPO_URL') ?: 'https://github.com/Risa101/auramatch-3.git'

def job = j.getItem('auramatch-deploy') ?: j.createProject(WorkflowJob, 'auramatch-deploy')
job.setDescription('กด Build Now -> ดึงโค้ดล่าสุดจาก main แล้ว deploy')

def scm = new GitSCM(GitSCM.createRepoList(repo, null), [new BranchSpec('*/main')], null, null, [])
job.setDefinition(new CpsScmFlowDefinition(scm, 'Jenkinsfile'))
job.removeProperty(ParametersDefinitionProperty)
job.save()
