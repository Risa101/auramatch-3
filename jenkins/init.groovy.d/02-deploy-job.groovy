// สร้าง/อัปเดต job "auramatch-deploy" ให้อัตโนมัติทุกครั้งที่ Jenkins start
import jenkins.model.Jenkins
import hudson.model.*
import hudson.plugins.git.BranchSpec
import hudson.plugins.git.GitSCM
import org.jenkinsci.plugins.workflow.job.WorkflowJob
import org.jenkinsci.plugins.workflow.cps.CpsScmFlowDefinition

def j = Jenkins.get()
def repo = System.getenv('REPO_URL') ?: 'https://github.com/Risa101/auramatch-3.git'
def target = System.getenv('DEPLOY_TARGET') ?: 'local'

def job = j.getItem('auramatch-deploy') ?: j.createProject(WorkflowJob, 'auramatch-deploy')
job.setDescription('เลือก ENV แล้วกด Build -> ดึงโค้ดจาก branch นั้นแล้ว deploy')

// branch = ค่าที่เลือกใน ENV (dev / uat / prod)
def scm = new GitSCM(GitSCM.createRepoList(repo, null), [new BranchSpec('*/${ENV}')], null, null, [])
def definition = new CpsScmFlowDefinition(scm, 'Jenkinsfile')
definition.setLightweight(false)
job.setDefinition(definition)

job.removeProperty(ParametersDefinitionProperty)
job.addProperty(new ParametersDefinitionProperty(
  new ChoiceParameterDefinition('ENV', ['dev', 'uat', 'prod'] as String[], 'จะ deploy environment ไหน'),
  new StringParameterDefinition('DEPLOY_TARGET', target, 'local = Docker เครื่องเดียวกับ Jenkins, หรือ user@host เพื่อส่งทาง ssh')
))
job.save()
