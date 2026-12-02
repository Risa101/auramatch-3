// เปิด Jenkins ให้ใครก็เข้าได้ ไม่ต้อง login (เครือข่ายปิด)
import jenkins.model.Jenkins
import hudson.security.SecurityRealm
import hudson.security.AuthorizationStrategy

def j = Jenkins.get()
j.setSecurityRealm(SecurityRealm.NO_AUTHENTICATION)
j.setAuthorizationStrategy(new AuthorizationStrategy.Unsecured())
j.setCrumbIssuer(null)
j.setNumExecutors(2)
j.save()
