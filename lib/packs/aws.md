# Pack: AWS

Load for AWS code, IAM policies, and infrastructure-as-code (Terraform, CloudFormation, CDK, Serverless, SAM) that targets AWS (Amazon Web Services). A check suggests where to look; it proves nothing on its own.

## IAM (who may do what)

- **Does a policy use wildcard actions or resources?** `"Action": "*"`, `"s3:*"`, `"Resource": "*"` on write or admin actions, or `Allow` with `NotAction`. Why: one stolen credential or one bug then reaches everything. Good: named actions on named ARNs; IAM Access Analyzer policy validation in CI.
- **Can the principal grant itself more rights?** Risky actions: `iam:PassRole` with `"Resource": "*"` (pass an admin role to a new Lambda, EC2 instance, Glue job or CloudFormation stack), `iam:CreatePolicyVersion`, `iam:Put*Policy`, `iam:Attach*Policy`, `iam:CreateAccessKey`, `iam:UpdateAssumeRolePolicy`, `lambda:UpdateFunctionCode` on a more privileged function, `ssm:SendCommand`. Good: `PassRole` limited to named role ARNs with an `iam:PassedToService` condition; permission boundaries on roles that can create roles.
- **Are long-lived access keys used in code or CI?** Good: roles: OIDC for CI (see the github-cicd pack), instance and task roles for compute.

## Trust and resource policies

- **Can another account assume a role too easily?** Why: a third party's role trust without an `sts:ExternalId` condition lets any of their other customers point the vendor at your role (a confused deputy). `"Principal": {"AWS": "*"}` lets any AWS account try. Good: `ExternalId` for vendors, `aws:PrincipalOrgID` for your own organization, exact account ARNs otherwise.
- **Does a resource policy trust an AWS service without `aws:SourceArn` or `aws:SourceAccount`?** Why: the same service acting for another account can then use your resource. Good: both conditions on SNS, SQS, S3, Lambda and KMS policies that name a service principal.
- **Does any resource policy allow `"Principal": "*"`?** S3 bucket, SQS queue, SNS topic, KMS key, Secrets Manager secret, ECR repo, Lambda permission. Good: named principals, or `*` only with a restricting condition (`aws:PrincipalOrgID`, `aws:SourceVpce`).

## Public exposure

- **Is an S3 bucket public?** A bucket policy with `"Principal": "*"`, a `public-read` ACL, or Block Public Access turned off at account or bucket level. Good: Block Public Access on for the account; public content served through CloudFront with origin access control.
- **Is a snapshot or image public?** RDS snapshot `restore` attribute `all`, EBS `createVolumePermission` group `all`, a public AMI. Good: never public; shared only with named accounts, encrypted with a customer-managed key.
- **Does a Lambda function URL use `AuthType: NONE`?** Why: anyone on the internet can call it. Good: `AWS_IAM`, or verified authentication in the function code; or API Gateway with an authorizer.
- **Is a security group open to `0.0.0.0/0` or `::/0` on admin or data ports?** 22, 3389, 3306, 5432, 1433, 27017, 6379, 9200, 11211, 2375. Good: only 80 and 443 to load balancers from the internet; admin access through SSM Session Manager.
- **Does an API Gateway route or AppSync field have no authorizer?** Good: an authorizer on every route, with public routes listed on purpose.

## Secrets and credentials

- **Are secrets in Lambda environment variables, ECS `environment`, EC2 user data, CloudFormation parameters without `NoEcho`, or SSM `String` parameters?** Why: anyone with read access to the configuration sees them. Good: Secrets Manager or SSM `SecureString`, loaded at runtime or through ECS `secrets`.
- **Does Terraform state hold secrets?** Why: state stores every value in plain text. Good: remote state encrypted, with tight access and versioning.
- **Do EC2 instances allow instance metadata version 1?** Why: a server-side request forgery (SSRF) bug can then read the role's credentials from `169.254.169.254`. Good: `HttpTokens: required`, and a hop limit of 1 unless containers need metadata.

## Logging and detection

- **Does the change turn off or narrow logging?** CloudTrail stopped, deleted, single-region, or without log file validation; GuardDuty disabled; VPC flow logs or S3 access logs removed. Good: an organization-wide, multi-region trail into a locked-down bucket.

## Cognito

- **Can users write their own attributes used for permissions?** Why: a writable `custom:role` or `custom:tenant_id` lets a user promote themselves or join another customer. Good: those attributes are read-only for app clients and set only by the backend.
- **Does an identity pool give unauthenticated users a role with real permissions, or is self sign-up on when it should not be?** Good: no unauthenticated role, or one with nothing but what the public page needs; sign-up off unless intended.
